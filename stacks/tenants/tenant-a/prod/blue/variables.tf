# Variables for Tenant A - Production - Blue Deployment

# ============================================================================
# AWS Configuration
# ============================================================================

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "aws_profile" {
  description = "AWS profile"
  type        = string
  default     = "default"
}

# ============================================================================
# Project Configuration
# ============================================================================

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "terraform-platform"
}

variable "tenant_name" {
  description = "Tenant name"
  type        = string
  default     = "tenant-a"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "prod"
}

variable "owner_email" {
  description = "Email of the infrastructure owner"
  type        = string
  default     = "devops@example.com"
}

# ============================================================================
# Network Configuration
# ============================================================================

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.1.0.0/16"
}

# ============================================================================
# Application Configuration
# ============================================================================

variable "app_name" {
  description = "Application name"
  type        = string
  default     = "app"
}

variable "container_image" {
  description = "Docker image for the application"
  type        = string
  default     = "nginx:latest"  # Replace with your application image
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 80
}

variable "container_environment" {
  description = "Environment variables for the container"
  type        = map(string)
  default     = {
    LOG_LEVEL = "info"
  }
}

variable "container_secrets" {
  description = "Secrets from AWS Secrets Manager or Parameter Store"
  type = list(object({
    name      = string
    valueFrom = string
  }))
  default = []
  # Example:
  # [
  #   {
  #     name      = "DATABASE_PASSWORD"
  #     valueFrom = "arn:aws:secretsmanager:us-east-1:123456789012:secret:db-password"
  #   }
  # ]
}

# ============================================================================
# ECS Configuration
# ============================================================================

variable "task_cpu" {
  description = "CPU units for the task (1024 = 1 vCPU)"
  type        = number
  default     = 512
}

variable "task_memory" {
  description = "Memory for the task in MB"
  type        = number
  default     = 1024
}

variable "desired_count" {
  description = "Desired number of tasks"
  type        = number
  default     = 2
}

variable "autoscaling_min_capacity" {
  description = "Minimum number of tasks"
  type        = number
  default     = 2
}

variable "autoscaling_max_capacity" {
  description = "Maximum number of tasks"
  type        = number
  default     = 10
}

variable "enable_ecs_exec" {
  description = "Enable ECS Exec for debugging"
  type        = bool
  default     = false
}

# ============================================================================
# ALB Configuration
# ============================================================================

variable "alb_ingress_cidr_blocks" {
  description = "CIDR blocks allowed to access ALB"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "alb_logs_bucket" {
  description = "S3 bucket for ALB access logs (from shared/global stack)"
  type        = string
  default     = ""  # Set from shared stack output
}

variable "acm_certificate_arn" {
  description = "ARN of ACM certificate for HTTPS"
  type        = string
  default     = ""  # Leave empty for HTTP only
}

variable "health_check_path" {
  description = "Health check path"
  type        = string
  default     = "/"
}

# ============================================================================
# Database Configuration
# ============================================================================

variable "db_name" {
  description = "Database name"
  type        = string
  default     = "appdb"
}

variable "db_username" {
  description = "Database master username"
  type        = string
  default     = "dbadmin"
}

variable "db_password" {
  description = "Database master password"
  type        = string
  sensitive   = true
  # IMPORTANT: Use AWS Secrets Manager in production!
  # Don't store passwords in code or tfvars files
}

variable "db_engine_version" {
  description = "PostgreSQL engine version"
  type        = string
  default     = "15.4"
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t3.small"
}

variable "db_allocated_storage" {
  description = "Allocated storage in GB"
  type        = number
  default     = 20
}

variable "db_max_allocated_storage" {
  description = "Maximum allocated storage for autoscaling"
  type        = number
  default     = 100
}

# ============================================================================
# Monitoring Configuration
# ============================================================================

variable "sns_alarm_topic_arn" {
  description = "SNS topic ARN for CloudWatch alarms"
  type        = string
  default     = ""  # Set from shared stack output
}
