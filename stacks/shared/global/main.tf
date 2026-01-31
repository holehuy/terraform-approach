# Shared/Global Infrastructure Stack
# This stack contains shared resources used across all tenants and environments
#
# Resources:
#   - Shared VPC (optional, if you want a shared network)
#   - ACM certificates
#   - Route53 zones
#   - S3 buckets for logs, artifacts
#   - IAM roles and policies
#   - KMS keys
#   - etc.

# Example: Shared VPC for management/monitoring
# Uncomment if needed
# module "shared_vpc" {
#   source = "../../../modules/network/aws"
#
#   name_prefix        = "${var.project_name}-shared"
#   environment        = "shared"
#   vpc_cidr           = "10.0.0.0/16"
#   availability_zones = data.aws_availability_zones.available.names
#
#   # Single NAT gateway for cost optimization in shared VPC
#   enable_nat_gateway = true
#   single_nat_gateway = true
#
#   # Enable flow logs
#   enable_flow_logs = true
#
#   tags = {
#     Purpose = "Shared infrastructure"
#   }
# }

# Example: S3 Bucket for ALB Access Logs
resource "aws_s3_bucket" "alb_logs" {
  bucket = "${var.project_name}-alb-logs-${data.aws_region.current.name}"

  tags = {
    Name    = "${var.project_name}-alb-logs"
    Purpose = "ALB access logs"
  }
}

resource "aws_s3_bucket_versioning" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  rule {
    id     = "delete-old-logs"
    status = "Enabled"

    expiration {
      days = 90
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }
  }
}

resource "aws_s3_bucket_public_access_block" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# S3 Bucket Policy for ALB Access Logs
resource "aws_s3_bucket_policy" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowELBRootAccount"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${local.elb_service_account}:root"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.alb_logs.arn}/*"
      },
      {
        Sid    = "AWSLogDeliveryWrite"
        Effect = "Allow"
        Principal = {
          Service = "delivery.logs.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.alb_logs.arn}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl" = "bucket-owner-full-control"
          }
        }
      },
      {
        Sid    = "AWSLogDeliveryAclCheck"
        Effect = "Allow"
        Principal = {
          Service = "delivery.logs.amazonaws.com"
        }
        Action   = "s3:GetBucketAcl"
        Resource = aws_s3_bucket.alb_logs.arn
      }
    ]
  })
}

# ELB Service Account per region
locals {
  elb_service_accounts = {
    us-east-1      = "127311923021"
    us-east-2      = "033677994240"
    us-west-1      = "027434742980"
    us-west-2      = "797873946194"
    eu-west-1      = "156460612806"
    eu-central-1   = "054676820928"
    ap-southeast-1 = "114774131450"
    ap-northeast-1 = "582318560864"
  }
  elb_service_account = lookup(local.elb_service_accounts, data.aws_region.current.name, "127311923021")
}

# Example: KMS Key for encryption
resource "aws_kms_key" "main" {
  description             = "${var.project_name} encryption key"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = {
    Name    = "${var.project_name}-kms-key"
    Purpose = "Encryption for application resources"
  }
}

resource "aws_kms_alias" "main" {
  name          = "alias/${var.project_name}"
  target_key_id = aws_kms_key.main.key_id
}

# Example: SNS Topic for alerts
resource "aws_sns_topic" "alerts" {
  name = "${var.project_name}-alerts"

  tags = {
    Name    = "${var.project_name}-alerts"
    Purpose = "Monitoring and alerting"
  }
}

# Example: CloudWatch Log Group for centralized logging
resource "aws_cloudwatch_log_group" "centralized" {
  name              = "/aws/${var.project_name}/centralized"
  retention_in_days = 30

  tags = {
    Name    = "${var.project_name}-centralized-logs"
    Purpose = "Centralized logging"
  }
}
