# Terraform Backend Configuration
# Shared/Global Stack - For shared infrastructure resources
#
# Initialize with:
#   cd stacks/shared/global
#   terraform init -backend-config=../../../.terraform-backend/backend-config.tfvars
#
# Or use Makefile:
#   make init STACK=shared/global

terraform {
  backend "s3" {
    # State file path for shared/global resources
    key = "shared/global/terraform.tfstate"

    # Common backend configuration loaded from backend-config.tfvars:
    # - bucket  (S3 bucket name)
    # - region  (AWS region)
    # - encrypt (encryption enabled)
    # - profile (AWS profile)

    # Native S3 locking enabled automatically (no DynamoDB required)
  }
}
