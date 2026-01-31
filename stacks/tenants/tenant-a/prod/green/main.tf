# Tenant A - Production - Blue Deployment
# This stack demonstrates green/green deployment pattern
#
# Architecture:
#   - Dedicated VPC per tenant
#   - ECS Fargate with ALB
#   - RDS PostgreSQL
#   - Auto-scaling enabled
#   - Multi-AZ deployment

locals {
  name_prefix = "${var.project_name}-${var.tenant_name}-${var.environment}"

  # Use first 2 AZs for cost optimization
  availability_zones = slice(data.aws_availability_zones.available.names, 0, 2)
}

# ============================================================================
# NETWORK
# ============================================================================

module "vpc" {
  source = "../../../../../modules/network/aws"

  name_prefix        = "${local.name_prefix}-green"
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  availability_zones = local.availability_zones

  # Production: High Availability with multi-AZ NAT
  enable_nat_gateway = true
  single_nat_gateway = false  # Multi-AZ for production

  # Security
  enable_flow_logs = true

  # VPC Endpoints for cost optimization
  enable_s3_endpoint = true

  tags = {
    Tenant     = var.tenant_name
    Deployment = "green"
  }
}

# ============================================================================
# COMPUTE - ECS Blue/Green
# ============================================================================

module "ecs_green" {
  source = "../../../../../modules/compute/aws/ecs-green-green"

  name_prefix      = local.name_prefix
  environment      = var.environment
  deployment_color = "green"

  # Network
  vpc_id          = module.vpc.vpc_id
  subnet_ids      = module.vpc.private_subnet_ids
  alb_subnet_ids  = module.vpc.public_subnet_ids

  # Container
  container_name  = var.app_name
  container_image = var.container_image
  container_port  = var.container_port

  container_environment = merge(
    var.container_environment,
    {
      ENVIRONMENT      = var.environment
      DEPLOYMENT_COLOR = "green"
      DATABASE_HOST    = module.database.db_instance_address
      DATABASE_PORT    = tostring(module.database.db_instance_port)
      DATABASE_NAME    = module.database.db_instance_name
    }
  )

  # Secrets (passwords stored in AWS Secrets Manager)
  container_secrets = var.container_secrets

  # Task sizing
  task_cpu    = var.task_cpu
  task_memory = var.task_memory

  # Service sizing
  desired_count = var.desired_count

  # Auto-scaling
  enable_autoscaling        = true
  autoscaling_min_capacity  = var.autoscaling_min_capacity
  autoscaling_max_capacity  = var.autoscaling_max_capacity
  autoscaling_cpu_target    = 70
  autoscaling_memory_target = 80

  # ALB Configuration
  alb_internal           = false
  alb_ingress_cidr_blocks = var.alb_ingress_cidr_blocks

  # HTTPS (uncomment if you have ACM certificate)
  # alb_certificate_arn    = var.acm_certificate_arn
  # alb_ssl_policy         = "ELBSecurityPolicy-TLS13-1-2-2021-06"

  # Access logs (using shared bucket from global stack)
  alb_access_logs_bucket = var.alb_logs_bucket

  # Health checks
  health_check_path                = var.health_check_path
  health_check_interval            = 30
  health_check_timeout             = 5
  health_check_healthy_threshold   = 2
  health_check_unhealthy_threshold = 3
  health_check_grace_period        = 60

  # Blue/Green deployment settings
  deployment_maximum_percent         = 200
  deployment_minimum_healthy_percent = 100

  # Monitoring
  enable_container_insights = true
  log_retention_days        = 30

  # Debugging
  enable_execute_command = var.enable_ecs_exec

  tags = {
    Tenant     = var.tenant_name
    Deployment = "green"
  }
}

# ============================================================================
# DATABASE - RDS PostgreSQL
# ============================================================================

module "database" {
  source = "../../../../../modules/database/aws"

  name_prefix = "${local.name_prefix}-green"
  environment = var.environment

  # Network
  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnet_ids

  # Allow access from ECS tasks
  allowed_security_group_ids = [module.ecs_green.ecs_security_group_id]

  # Engine
  engine          = "postgres"
  engine_version  = var.db_engine_version
  instance_class  = var.db_instance_class

  # Storage
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  # Database
  database_name   = var.db_name
  master_username = var.db_username
  master_password = var.db_password  # Use sensitive variable or AWS Secrets Manager
  port            = 5432

  # High Availability
  multi_az = true

  # Backup
  backup_retention_period = 7
  backup_window          = "03:00-04:00"
  maintenance_window     = "sun:04:00-sun:05:00"
  skip_final_snapshot    = false

  # Monitoring
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]
  monitoring_interval             = 60
  performance_insights_enabled    = true

  # Security
  deletion_protection = var.environment == "prod"

  tags = {
    Tenant     = var.tenant_name
    Deployment = "green"
  }
}

# ============================================================================
# MONITORING & ALERTS
# ============================================================================

# CloudWatch Alarms for ECS
resource "aws_cloudwatch_metric_alarm" "ecs_cpu_high" {
  alarm_name          = "${local.name_prefix}-green-ecs-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/ECS"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "ECS CPU utilization is too high"
  treat_missing_data  = "notBreaching"

  dimensions = {
    ClusterName = module.ecs_green.cluster_name
    ServiceName = module.ecs_green.service_name
  }

  alarm_actions = var.sns_alarm_topic_arn != "" ? [var.sns_alarm_topic_arn] : []
}

# CloudWatch Alarm for ALB Target Health
resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_targets" {
  alarm_name          = "${local.name_prefix}-green-alb-unhealthy-targets"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "UnHealthyHostCount"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Average"
  threshold           = 0
  alarm_description   = "ALB has unhealthy targets"
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = module.ecs_green.alb_arn
    TargetGroup  = module.ecs_green.target_group_arn
  }

  alarm_actions = var.sns_alarm_topic_arn != "" ? [var.sns_alarm_topic_arn] : []
}

# ============================================================================
# OUTPUTS EXPORTED FOR REFERENCE
# ============================================================================

# These outputs can be used by monitoring tools, other stacks, or for display
