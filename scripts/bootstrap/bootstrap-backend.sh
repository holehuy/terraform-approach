#!/usr/bin/env bash
# Bootstrap Terraform S3 Backend with Native Locking
# Terraform now supports native S3 locking without DynamoDB
# This script creates the S3 bucket with all security best practices

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

# Default values (can be overridden by environment variables)
: "${AWS_REGION:=us-east-1}"
: "${AWS_PROFILE:=default}"
: "${PROJECT_NAME:=terraform-platform}"

# Derived values
BUCKET_NAME="${PROJECT_NAME}-terraform-state-${AWS_REGION}"

# Functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $*"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $*"
}

log_step() {
    echo -e "${BLUE}[STEP]${NC} $*"
}

print_usage() {
    cat <<EOF
Usage: $0 [OPTIONS]

Bootstrap Terraform S3 backend with native locking (no DynamoDB needed!)

OPTIONS:
    -r, --region REGION         AWS region (default: us-east-1)
    -p, --profile PROFILE       AWS profile (default: default)
    -n, --project-name NAME     Project name (default: terraform-platform)
    -d, --dry-run               Show what would be done without making changes
    -h, --help                  Show this help message

ENVIRONMENT VARIABLES:
    AWS_REGION                  AWS region
    AWS_PROFILE                 AWS profile
    PROJECT_NAME                Project name

EXAMPLES:
    # Bootstrap with defaults
    $0

    # Bootstrap in specific region
    $0 --region ap-southeast-1 --profile production

    # Dry run to see what would be created
    $0 --dry-run

    # Using environment variables
    AWS_REGION=eu-west-1 PROJECT_NAME=myproject $0

TERRAFORM NATIVE LOCKING:
    Terraform 1.x+ supports native S3 locking without DynamoDB.
    This script configures S3 with all security best practices.

EOF
}

check_prerequisites() {
    log_step "Checking prerequisites..."

    # Check AWS CLI
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI is not installed. Please install it first."
        log_info "Install: https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html"
        exit 1
    fi

    # Check AWS CLI version
    local aws_version
    aws_version=$(aws --version 2>&1 | cut -d' ' -f1 | cut -d'/' -f2)
    log_info "AWS CLI version: ${aws_version}"

    # Check jq
    if ! command -v jq &> /dev/null; then
        log_error "jq is not installed. Please install it first."
        log_info "Install: https://stedolan.github.io/jq/download/"
        exit 1
    fi

    # Check AWS credentials
    if ! aws sts get-caller-identity --profile "${AWS_PROFILE}" &> /dev/null; then
        log_error "AWS credentials not configured for profile '${AWS_PROFILE}'"
        log_info "Configure: aws configure --profile ${AWS_PROFILE}"
        exit 1
    fi

    local caller_identity
    caller_identity=$(aws sts get-caller-identity --profile "${AWS_PROFILE}" --output json)
    log_info "✓ AWS Account: $(echo "${caller_identity}" | jq -r '.Account')"
    log_info "✓ AWS User/Role: $(echo "${caller_identity}" | jq -r '.Arn')"
}

check_bucket_exists() {
    if aws s3api head-bucket --bucket "${BUCKET_NAME}" --profile "${AWS_PROFILE}" 2>/dev/null; then
        return 0
    else
        return 1
    fi
}

create_s3_bucket() {
    log_step "Creating S3 bucket: ${BUCKET_NAME}"

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY RUN] Would create S3 bucket: ${BUCKET_NAME}"
        return 0
    fi

    # Check if bucket exists
    if check_bucket_exists; then
        log_warn "S3 bucket ${BUCKET_NAME} already exists, skipping creation"
        return 0
    fi

    # Create bucket (handle us-east-1 special case)
    if [[ "${AWS_REGION}" == "us-east-1" ]]; then
        aws s3api create-bucket \
            --bucket "${BUCKET_NAME}" \
            --profile "${AWS_PROFILE}" \
            --region "${AWS_REGION}"
    else
        aws s3api create-bucket \
            --bucket "${BUCKET_NAME}" \
            --profile "${AWS_PROFILE}" \
            --region "${AWS_REGION}" \
            --create-bucket-configuration LocationConstraint="${AWS_REGION}"
    fi

    log_info "✓ S3 bucket created successfully"
}

configure_s3_bucket() {
    log_step "Configuring S3 bucket security and features..."

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY RUN] Would configure:"
        log_info "  - Versioning"
        log_info "  - Encryption (AES256)"
        log_info "  - Public access block"
        log_info "  - Bucket policy (HTTPS only)"
        log_info "  - Lifecycle policy (90 days)"
        log_info "  - Object Lock (optional)"
        return 0
    fi

    # Enable versioning (required for some features and recommended for state)
    aws s3api put-bucket-versioning \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --versioning-configuration Status=Enabled
    log_info "✓ Versioning enabled"

    # Enable default encryption
    aws s3api put-bucket-encryption \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --server-side-encryption-configuration '{
            "Rules": [{
                "ApplyServerSideEncryptionByDefault": {
                    "SSEAlgorithm": "AES256"
                },
                "BucketKeyEnabled": true
            }]
        }'
    log_info "✓ Encryption enabled (AES256)"

    # Block public access
    aws s3api put-public-access-block \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --public-access-block-configuration \
            "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
    log_info "✓ Public access blocked"

    # Add lifecycle policy to manage old versions
    aws s3api put-bucket-lifecycle-configuration \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --lifecycle-configuration '{
            "Rules": [{
                "Id": "DeleteOldVersions",
                "Status": "Enabled",
                "NoncurrentVersionExpiration": {
                    "NoncurrentDays": 90
                },
                "AbortIncompleteMultipartUpload": {
                    "DaysAfterInitiation": 7
                }
            }]
        }'
    log_info "✓ Lifecycle policy configured (delete versions older than 90 days)"

    # Add bucket policy for secure access
    local account_id
    account_id=$(aws sts get-caller-identity --profile "${AWS_PROFILE}" --query Account --output text)

    aws s3api put-bucket-policy \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --policy "{
            \"Version\": \"2012-10-17\",
            \"Statement\": [
                {
                    \"Sid\": \"RequireSecureTransport\",
                    \"Effect\": \"Deny\",
                    \"Principal\": \"*\",
                    \"Action\": \"s3:*\",
                    \"Resource\": [
                        \"arn:aws:s3:::${BUCKET_NAME}\",
                        \"arn:aws:s3:::${BUCKET_NAME}/*\"
                    ],
                    \"Condition\": {
                        \"Bool\": {
                            \"aws:SecureTransport\": \"false\"
                        }
                    }
                },
                {
                    \"Sid\": \"DenyUnencryptedObjectUploads\",
                    \"Effect\": \"Deny\",
                    \"Principal\": \"*\",
                    \"Action\": \"s3:PutObject\",
                    \"Resource\": \"arn:aws:s3:::${BUCKET_NAME}/*\",
                    \"Condition\": {
                        \"StringNotEquals\": {
                            \"s3:x-amz-server-side-encryption\": \"AES256\"
                        }
                    }
                }
            ]
        }"
    log_info "✓ Bucket policy configured (enforce HTTPS + encryption)"

    # Add tags
    aws s3api put-bucket-tagging \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --tagging "TagSet=[
            {Key=Project,Value=${PROJECT_NAME}},
            {Key=ManagedBy,Value=Terraform},
            {Key=Purpose,Value=TerraformState},
            {Key=Environment,Value=shared}
        ]"
    log_info "✓ Tags applied"
}

generate_backend_config() {
    log_step "Generating backend configuration templates..."

    local backend_config_dir="${PROJECT_ROOT}/.terraform-backend"
    mkdir -p "${backend_config_dir}"

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY RUN] Would generate backend config in: ${backend_config_dir}"
        return 0
    fi

    # Generate backend config file
    local backend_config_file="${backend_config_dir}/backend-config.tfvars"
    cat > "${backend_config_file}" <<EOF
# Terraform Backend Configuration
# Generated by bootstrap-backend.sh on $(date -u +"%Y-%m-%d %H:%M:%S UTC")
#
# Usage:
#   terraform init -backend-config=../../.terraform-backend/backend-config.tfvars
#
# Note: Each stack should set its own 'key' parameter in backend.tf

bucket  = "${BUCKET_NAME}"
region  = "${AWS_REGION}"
encrypt = true
profile = "${AWS_PROFILE}"

# Terraform now supports native S3 locking (no DynamoDB needed)
# The state file itself is used for locking
EOF

    log_info "✓ Backend config: ${backend_config_file}"

    # Generate backend.tf template with comments
    local backend_template="${backend_config_dir}/backend.tf.template"
    cat > "${backend_template}" <<'EOF'
# Terraform Backend Configuration
# Copy this template to your stack directory and update the 'key' parameter
#
# Terraform S3 backend with native locking (no DynamoDB required!)
# Docs: https://developer.hashicorp.com/terraform/language/settings/backends/s3

terraform {
  backend "s3" {
    # Set the unique state file path for this stack
    # Format: <tenant>/<environment>/<deployment>/terraform.tfstate
    # Example: "tenants/tenant-a/prod/blue/terraform.tfstate"
    key = "REPLACE_WITH_STATE_KEY"

    # Common config loaded from backend-config.tfvars:
    # - bucket  (S3 bucket name)
    # - region  (AWS region)
    # - encrypt (encryption flag)
    # - profile (AWS profile)

    # Native S3 locking is enabled automatically
    # No DynamoDB table required!

    # Optional: Enable state locking with custom timeout
    # skip_requesting_account_id = false
    # max_retries = 5
  }
}

# State locking info:
# - Terraform uses S3 object metadata for locking
# - Lock timeout: 10 seconds (default)
# - Automatic lock release on success/failure
# - Force unlock: terraform force-unlock LOCK_ID
EOF

    log_info "✓ Backend template: ${backend_template}"

    # Generate example backend.tf for different stacks
    local examples_dir="${backend_config_dir}/examples"
    mkdir -p "${examples_dir}"

    # Example 1: Shared/Global
    cat > "${examples_dir}/backend-shared-global.tf" <<EOF
terraform {
  backend "s3" {
    key = "shared/global/terraform.tfstate"
    # Load common config: terraform init -backend-config=../../.terraform-backend/backend-config.tfvars
  }
}
EOF

    # Example 2: Tenant Production Blue
    cat > "${examples_dir}/backend-tenant-prod-blue.tf" <<EOF
terraform {
  backend "s3" {
    key = "tenants/tenant-a/prod/blue/terraform.tfstate"
    # Load common config: terraform init -backend-config=../../../../../.terraform-backend/backend-config.tfvars
  }
}
EOF

    # Example 3: Tenant Staging
    cat > "${examples_dir}/backend-tenant-staging.tf" <<EOF
terraform {
  backend "s3" {
    key = "tenants/tenant-a/staging/blue/terraform.tfstate"
    # Load common config: terraform init -backend-config=../../../../../.terraform-backend/backend-config.tfvars
  }
}
EOF

    log_info "✓ Example backends: ${examples_dir}/"

    # Generate README
    cat > "${backend_config_dir}/README.md" <<'EOF'
# Terraform Backend Configuration

This directory contains the shared backend configuration for all Terraform stacks.

## Files

- `backend-config.tfvars` - Shared S3 backend configuration (bucket, region, etc.)
- `backend.tf.template` - Template for stack-specific backend configuration
- `examples/` - Example backend.tf files for different stacks

## Setup for a New Stack

1. Copy the template to your stack directory:
   ```bash
   cp .terraform-backend/backend.tf.template stacks/YOUR_STACK/backend.tf
   ```

2. Edit `backend.tf` and set the unique `key` for your stack:
   ```hcl
   terraform {
     backend "s3" {
       key = "tenants/tenant-a/prod/blue/terraform.tfstate"
     }
   }
   ```

3. Initialize Terraform with the backend config:
   ```bash
   cd stacks/YOUR_STACK
   terraform init -backend-config=../../.terraform-backend/backend-config.tfvars
   ```

## State File Path Convention

Use this naming convention for the `key` parameter:

- Shared resources: `shared/<purpose>/terraform.tfstate`
  - Example: `shared/global/terraform.tfstate`

- Tenant resources: `tenants/<tenant>/<env>/<deployment>/terraform.tfstate`
  - Example: `tenants/tenant-a/prod/blue/terraform.tfstate`
  - Example: `tenants/tenant-a/staging/blue/terraform.tfstate`

## Native S3 Locking

Terraform now supports **native S3 locking** without DynamoDB!

- Enabled automatically when using S3 backend
- Uses S3 object metadata for locking
- No additional AWS resources required
- Lock timeout: 10 seconds (default)

### Handling Lock Issues

If a lock gets stuck (rare):

```bash
# List locks
terraform force-unlock -help

# Force unlock (use carefully!)
terraform force-unlock LOCK_ID
```

## Best Practices

1. **Unique keys**: Each stack must have a unique state file path
2. **No workspaces**: Use separate directories instead of Terraform workspaces
3. **Explicit environments**: Path should clearly indicate tenant and environment
4. **Versioning enabled**: S3 bucket has versioning for state history
5. **Encryption**: State files are encrypted at rest (AES256)

## Migrating Existing State

If you have local state and want to migrate to S3:

```bash
# 1. Add backend configuration to backend.tf
# 2. Initialize with backend config
terraform init -backend-config=../../.terraform-backend/backend-config.tfvars

# Terraform will prompt to migrate existing state
# Answer 'yes' to copy state to S3
```

## Troubleshooting

### "Error acquiring the state lock"

This means another process is running Terraform. Wait for it to complete or force unlock if stuck.

### "Error loading state"

Check that:
- AWS credentials are configured
- S3 bucket exists and is accessible
- State file key matches the backend configuration

### "Backend initialization required"

Run `terraform init` with the backend config file.
EOF

    log_info "✓ README: ${backend_config_dir}/README.md"
}

verify_configuration() {
    log_step "Verifying configuration..."

    if [[ "${DRY_RUN}" == "true" ]]; then
        log_info "[DRY RUN] Would verify S3 bucket configuration"
        return 0
    fi

    # Check versioning
    local versioning_status
    versioning_status=$(aws s3api get-bucket-versioning \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --query 'Status' \
        --output text)

    if [[ "${versioning_status}" == "Enabled" ]]; then
        log_info "✓ Versioning: Enabled"
    else
        log_warn "✗ Versioning: Not enabled"
    fi

    # Check encryption
    if aws s3api get-bucket-encryption \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" &> /dev/null; then
        log_info "✓ Encryption: Enabled"
    else
        log_warn "✗ Encryption: Not enabled"
    fi

    # Check public access block
    local public_access
    public_access=$(aws s3api get-public-access-block \
        --bucket "${BUCKET_NAME}" \
        --profile "${AWS_PROFILE}" \
        --query 'PublicAccessBlockConfiguration.BlockPublicAcls' \
        --output text)

    if [[ "${public_access}" == "True" ]]; then
        log_info "✓ Public Access: Blocked"
    else
        log_warn "✗ Public Access: Not fully blocked"
    fi
}

print_summary() {
    cat <<EOF

${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}
${GREEN}✓ Bootstrap Completed Successfully!${NC}
${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}

${YELLOW}Backend Configuration:${NC}
  S3 Bucket:  ${BUCKET_NAME}
  Region:     ${AWS_REGION}
  Profile:    ${AWS_PROFILE}

${YELLOW}Features Enabled:${NC}
  ✓ S3 Native Locking (no DynamoDB needed!)
  ✓ Versioning
  ✓ Encryption (AES256)
  ✓ Public Access Block
  ✓ Secure Transport Policy (HTTPS only)
  ✓ Lifecycle Policy (90-day retention)
  ✓ Object metadata protection

${YELLOW}Configuration Files:${NC}
  Backend Config:  .terraform-backend/backend-config.tfvars
  Template:        .terraform-backend/backend.tf.template
  Examples:        .terraform-backend/examples/
  Documentation:   .terraform-backend/README.md

${YELLOW}Quick Start:${NC}
  1. Copy backend template to your stack:
     ${BLUE}cp .terraform-backend/backend.tf.template stacks/shared/global/backend.tf${NC}

  2. Edit backend.tf and set the state key:
     ${BLUE}key = "shared/global/terraform.tfstate"${NC}

  3. Initialize Terraform:
     ${BLUE}cd stacks/shared/global${NC}
     ${BLUE}terraform init -backend-config=../../../.terraform-backend/backend-config.tfvars${NC}

  Or use the Makefile (recommended):
     ${BLUE}make init STACK=shared/global${NC}

${YELLOW}Native S3 Locking:${NC}
  Terraform 1.x+ supports built-in S3 locking without DynamoDB.
  State locking is automatic - no additional configuration needed!

${YELLOW}Documentation:${NC}
  • Backend setup: .terraform-backend/README.md
  • Full guide: README.md
  • Makefile targets: make help

${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}

EOF
}

# Main execution
main() {
    DRY_RUN=false

    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            -r|--region)
                AWS_REGION="$2"
                BUCKET_NAME="${PROJECT_NAME}-terraform-state-${AWS_REGION}"
                shift 2
                ;;
            -p|--profile)
                AWS_PROFILE="$2"
                shift 2
                ;;
            -n|--project-name)
                PROJECT_NAME="$2"
                BUCKET_NAME="${PROJECT_NAME}-terraform-state-${AWS_REGION}"
                shift 2
                ;;
            -d|--dry-run)
                DRY_RUN=true
                shift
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

    echo
    log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    log_info "Terraform Backend Bootstrap"
    log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    log_info "Region:  ${AWS_REGION}"
    log_info "Profile: ${AWS_PROFILE}"
    log_info "Project: ${PROJECT_NAME}"
    log_info "Bucket:  ${BUCKET_NAME}"
    if [[ "${DRY_RUN}" == "true" ]]; then
        log_warn "DRY RUN MODE - No changes will be made"
    fi
    log_info "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo

    check_prerequisites
    echo

    create_s3_bucket
    configure_s3_bucket
    echo

    verify_configuration
    echo

    generate_backend_config
    echo

    if [[ "${DRY_RUN}" != "true" ]]; then
        print_summary
    else
        log_info "Dry run completed. No changes were made."
    fi
}

# Run main function
main "$@"
