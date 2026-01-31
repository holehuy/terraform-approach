# Terraform Backend Configuration
# Tenant A - Production - Blue Deployment
#
# Initialize with:
#   cd stacks/tenants/tenant-a/prod/green
#   terraform init -backend-config=../../../../../.terraform-backend/backend-config.tfvars
#
# Or use Makefile:
#   make init STACK=tenants/tenant-a/prod/green

terraform {
  backend "s3" {
    # State file path for tenant-a production green deployment
    key = "tenants/tenant-a/prod/green/terraform.tfstate"

    # Common backend configuration loaded from backend-config.tfvars:
    # - bucket  (S3 bucket name)
    # - region  (AWS region)
    # - encrypt (encryption enabled)
    # - profile (AWS profile)

    # Native S3 locking enabled automatically
  }
}
