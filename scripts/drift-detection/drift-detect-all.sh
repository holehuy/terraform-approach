#!/usr/bin/env bash
# Drift Detection Script - Check all stacks for drift
# Runs terraform plan -detailed-exitcode to detect infrastructure drift

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
STACKS_DIR="${PROJECT_ROOT}/stacks"

# Results tracking
TOTAL_STACKS=0
DRIFTED_STACKS=()
CLEAN_STACKS=()
ERROR_STACKS=()

log_info() {
    echo -e "${GREEN}[INFO]${NC} $*"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*"
}

log_drift() {
    echo -e "${YELLOW}[DRIFT]${NC} $*"
}

print_header() {
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}$*${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

discover_stacks() {
    log_info "Discovering stacks..."

    # Find all directories with backend.tf
    STACKS=$(find "${STACKS_DIR}" -name "backend.tf" -type f | \
        sed "s|${STACKS_DIR}/||" | \
        sed 's|/backend.tf||' | \
        sort)

    if [ -z "$STACKS" ]; then
        log_error "No stacks found in ${STACKS_DIR}"
        exit 1
    fi

    TOTAL_STACKS=$(echo "$STACKS" | wc -l | tr -d ' ')
    log_info "Found ${TOTAL_STACKS} stacks"
}

check_drift() {
    local stack=$1
    local stack_dir="${STACKS_DIR}/${stack}"

    print_header "Checking: ${stack}"

    cd "${stack_dir}"

    # Check if initialized
    if [ ! -d ".terraform" ]; then
        log_warn "Stack not initialized, skipping"
        ERROR_STACKS+=("${stack} (not initialized)")
        return
    fi

    # Run terraform plan with detailed exit code
    set +e
    terraform plan -detailed-exitcode -no-color > /dev/null 2>&1
    EXITCODE=$?
    set -e

    case $EXITCODE in
        0)
            log_info "✅ No drift detected"
            CLEAN_STACKS+=("${stack}")
            ;;
        1)
            log_error "❌ Error running plan"
            ERROR_STACKS+=("${stack} (plan error)")
            ;;
        2)
            log_drift "⚠️  DRIFT DETECTED!"
            DRIFTED_STACKS+=("${stack}")

            # Show drift details
            echo ""
            log_drift "Drift details for: ${stack}"
            terraform plan -no-color | head -50
            echo ""
            ;;
        *)
            log_error "❌ Unknown exit code: ${EXITCODE}"
            ERROR_STACKS+=("${stack} (unknown error)")
            ;;
    esac

    cd "${PROJECT_ROOT}"
}

print_summary() {
    echo ""
    print_header "Drift Detection Summary"
    echo ""
    echo "Total Stacks Checked: ${TOTAL_STACKS}"
    echo ""

    if [ ${#CLEAN_STACKS[@]} -gt 0 ]; then
        echo -e "${GREEN}✅ Clean Stacks (${#CLEAN_STACKS[@]}):${NC}"
        for stack in "${CLEAN_STACKS[@]}"; do
            echo "   - ${stack}"
        done
        echo ""
    fi

    if [ ${#DRIFTED_STACKS[@]} -gt 0 ]; then
        echo -e "${YELLOW}⚠️  Drifted Stacks (${#DRIFTED_STACKS[@]}):${NC}"
        for stack in "${DRIFTED_STACKS[@]}"; do
            echo "   - ${stack}"
        done
        echo ""
    fi

    if [ ${#ERROR_STACKS[@]} -gt 0 ]; then
        echo -e "${RED}❌ Error Stacks (${#ERROR_STACKS[@]}):${NC}"
        for stack in "${ERROR_STACKS[@]}"; do
            echo "   - ${stack}"
        done
        echo ""
    fi

    # Exit with appropriate code
    if [ ${#DRIFTED_STACKS[@]} -gt 0 ]; then
        echo -e "${YELLOW}⚠️  DRIFT DETECTED - Please review and remediate${NC}"
        echo ""
        echo "To fix drift, run:"
        for stack in "${DRIFTED_STACKS[@]}"; do
            echo "  make plan STACK=${stack}"
            echo "  make apply STACK=${stack}"
            echo ""
        done
        exit 2
    elif [ ${#ERROR_STACKS[@]} -gt 0 ]; then
        echo -e "${RED}❌ ERRORS DETECTED - Please investigate${NC}"
        exit 1
    else
        echo -e "${GREEN}✅ All stacks are clean - no drift detected${NC}"
        exit 0
    fi
}

# Main execution
main() {
    print_header "Terraform Drift Detection"
    echo "Timestamp: $(date -u +"%Y-%m-%d %H:%M:%S UTC")"
    echo ""

    discover_stacks

    for stack in $STACKS; do
        check_drift "${stack}"
        echo ""
    done

    print_summary
}

main "$@"
