#!/usr/bin/env bash
# Blue/Green Promotion Helper Script
# Assists with blue/green deployment promotion

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
TENANT=""
ENV=""
SOURCE_COLOR=""
TARGET_COLOR=""
AWS_PROFILE="${AWS_PROFILE:-default}"

log_info() {
    echo -e "${GREEN}[INFO]${NC} $*"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*"
}

print_usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Blue/Green Deployment Promotion Helper

OPTIONS:
    -t, --tenant TENANT         Tenant name (e.g., tenant-a)
    -e, --env ENV               Environment (prod/staging)
    -s, --source COLOR          Source color (current active: blue/green)
    -d, --dest COLOR            Destination color (new active: blue/green)
    -p, --profile PROFILE       AWS profile (default: default)
    -h, --help                  Show this help

EXAMPLES:
    # Promote from blue to green
    $0 --tenant tenant-a --env prod --source blue --dest green

    # Interactive mode
    $0

EOF
}

prompt_input() {
    read -p "Tenant name (e.g., tenant-a): " TENANT
    read -p "Environment (prod/staging): " ENV

    # Detect current deployment
    echo ""
    log_info "Available deployments:"
    ls -d stacks/tenants/${TENANT}/${ENV}/*/ 2>/dev/null | sed 's|/$||' | xargs -n1 basename || true
    echo ""

    read -p "Current active color (blue/green): " SOURCE_COLOR
    read -p "New target color (blue/green): " TARGET_COLOR
}

validate_inputs() {
    if [ -z "$TENANT" ] || [ -z "$ENV" ] || [ -z "$SOURCE_COLOR" ] || [ -z "$TARGET_COLOR" ]; then
        log_error "Missing required parameters"
        print_usage
        exit 1
    fi

    if [ "$SOURCE_COLOR" == "$TARGET_COLOR" ]; then
        log_error "Source and target colors must be different"
        exit 1
    fi

    if [ "$SOURCE_COLOR" != "blue" ] && [ "$SOURCE_COLOR" != "green" ]; then
        log_error "Source color must be 'blue' or 'green'"
        exit 1
    fi

    if [ "$TARGET_COLOR" != "blue" ] && [ "$TARGET_COLOR" != "green" ]; then
        log_error "Target color must be 'blue' or 'green'"
        exit 1
    fi
}

check_stacks_exist() {
    local source_stack="stacks/tenants/${TENANT}/${ENV}/${SOURCE_COLOR}"
    local target_stack="stacks/tenants/${TENANT}/${ENV}/${TARGET_COLOR}"

    if [ ! -d "$source_stack" ]; then
        log_error "Source stack not found: ${source_stack}"
        exit 1
    fi

    if [ ! -d "$target_stack" ]; then
        log_error "Target stack not found: ${target_stack}"
        exit 1
    fi

    log_info "✅ Source stack: ${source_stack}"
    log_info "✅ Target stack: ${target_stack}"
}

get_deployment_info() {
    local stack=$1
    local color=$2

    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}${color} Deployment Info${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

    cd "${stack}"

    if [ ! -d ".terraform" ]; then
        log_warn "Stack not initialized. Run: make init STACK=tenants/${TENANT}/${ENV}/${color}"
        cd - > /dev/null
        return 1
    fi

    # Get outputs
    if ! terraform output -json > /dev/null 2>&1; then
        log_warn "Cannot get outputs. Stack may not be deployed."
        cd - > /dev/null
        return 1
    fi

    local outputs=$(terraform output -json)

    # Extract key information
    local alb_dns=$(echo "$outputs" | jq -r '.alb_dns_name.value // empty')
    local app_url=$(echo "$outputs" | jq -r '.app_url.value // empty')
    local cluster=$(echo "$outputs" | jq -r '.ecs_cluster_name.value // empty')
    local service=$(echo "$outputs" | jq -r '.ecs_service_name.value // empty')

    echo "ALB DNS:      ${alb_dns}"
    echo "App URL:      ${app_url}"
    echo "ECS Cluster:  ${cluster}"
    echo "ECS Service:  ${service}"

    cd - > /dev/null
    echo ""

    # Test health
    if [ -n "$app_url" ]; then
        log_info "Testing health endpoint..."
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "${app_url}" || echo "000")

        if [ "$HTTP_CODE" -ge "200" ] && [ "$HTTP_CODE" -lt "400" ]; then
            log_info "✅ ${color} is healthy (HTTP ${HTTP_CODE})"
            return 0
        else
            log_error "❌ ${color} is unhealthy (HTTP ${HTTP_CODE})"
            return 1
        fi
    else
        log_warn "Cannot test health - no app URL"
        return 1
    fi
}

promotion_checklist() {
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}Pre-Promotion Checklist${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "Please verify:"
    echo "  [ ] Target (${TARGET_COLOR}) deployment is healthy"
    echo "  [ ] All tests passed"
    echo "  [ ] Database migrations completed (if any)"
    echo "  [ ] Feature flags configured"
    echo "  [ ] Monitoring dashboards ready"
    echo "  [ ] On-call team notified"
    echo "  [ ] Rollback plan confirmed"
    echo ""

    read -p "Have you completed all checks? (yes/no): " CONFIRM
    if [ "$CONFIRM" != "yes" ]; then
        log_error "Promotion cancelled"
        exit 1
    fi
}

perform_promotion() {
    echo ""
    echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${YELLOW}Promotion Steps${NC}"
    echo -e "${YELLOW}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "This script provides guidance for promotion. You need to:"
    echo ""
    echo "1. Update DNS/Load Balancer routing:"
    echo "   - Update Route53 weighted records"
    echo "   - Modify ALB listener rules"
    echo "   - Update API Gateway stages"
    echo ""
    echo "2. Monitor the cutover:"
    echo "   - Check CloudWatch metrics"
    echo "   - Monitor error rates"
    echo "   - Watch response times"
    echo ""
    echo "3. Verify traffic shift:"
    echo "   - Confirm ${TARGET_COLOR} is receiving traffic"
    echo "   - Check ${SOURCE_COLOR} traffic is draining"
    echo ""
    echo "4. (Optional) Scale down ${SOURCE_COLOR}:"
    echo "   - Reduce ECS desired count"
    echo "   - Keep for quick rollback if needed"
    echo ""

    cat <<'EOF'

Example Route53 update (adjust for your setup):

```bash
# Update Route53 weighted record
aws route53 change-resource-record-sets \
  --hosted-zone-id YOUR_ZONE_ID \
  --change-batch '{
    "Changes": [{
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "app.example.com",
        "Type": "CNAME",
        "SetIdentifier": "green",
        "Weight": 100,
        "TTL": 60,
        "ResourceRecords": [{"Value": "green-alb-dns-name"}]
      }
    }]
  }'
```

Example ALB listener rule update:

```bash
# Get target listener rule and update target group
aws elbv2 modify-rule \
  --rule-arn YOUR_RULE_ARN \
  --actions Type=forward,TargetGroupArn=GREEN_TARGET_GROUP_ARN
```

EOF

    echo ""
    log_info "After completing these steps, verify:"
    echo "  - Traffic is routing to ${TARGET_COLOR}"
    echo "  - Application is functioning correctly"
    echo "  - No elevated error rates"
    echo ""
}

rollback_info() {
    echo ""
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${RED}Rollback Instructions${NC}"
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo "If you need to rollback:"
    echo ""
    echo "1. Update routing back to ${SOURCE_COLOR}"
    echo "2. Verify ${SOURCE_COLOR} is still healthy"
    echo "3. Monitor traffic shift back"
    echo ""
    echo "Commands:"
    echo "  # Check source deployment"
    echo "  cd stacks/tenants/${TENANT}/${ENV}/${SOURCE_COLOR}"
    echo "  terraform output"
    echo ""
}

# Main execution
main() {
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -t|--tenant)
                TENANT="$2"
                shift 2
                ;;
            -e|--env)
                ENV="$2"
                shift 2
                ;;
            -s|--source)
                SOURCE_COLOR="$2"
                shift 2
                ;;
            -d|--dest)
                TARGET_COLOR="$2"
                shift 2
                ;;
            -p|--profile)
                AWS_PROFILE="$2"
                shift 2
                ;;
            -h|--help)
                print_usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                print_usage
                exit 1
                ;;
        esac
    done

    # Interactive mode if no args
    if [ -z "$TENANT" ]; then
        prompt_input
    fi

    validate_inputs
    check_stacks_exist

    # Get deployment info
    get_deployment_info "stacks/tenants/${TENANT}/${ENV}/${SOURCE_COLOR}" "${SOURCE_COLOR}" || true
    get_deployment_info "stacks/tenants/${TENANT}/${ENV}/${TARGET_COLOR}" "${TARGET_COLOR}" || true

    promotion_checklist
    perform_promotion
    rollback_info

    log_info "Promotion guidance complete!"
}

main "$@"
