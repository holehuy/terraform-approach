# Terraform and Provider Configuration
# Tenant A - Production - Blue Deployment

terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# AWS Provider Configuration
provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile

  # Default tags applied to all resources
  default_tags {
    tags = {
      Project     = var.project_name
      Tenant      = var.tenant_name
      Environment = var.environment
      Deployment  = "green"
      ManagedBy   = "Terraform"
      Stack       = "tenants/tenant-a/prod/green"
      Owner       = var.owner_email
    }
  }
}

# Data sources
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
data "aws_availability_zones" "available" {
  state = "available"
}
