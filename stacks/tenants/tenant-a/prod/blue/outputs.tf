# Outputs for Tenant A - Production - Blue Deployment

# ============================================================================
# Application URLs
# ============================================================================

output "app_url" {
  description = "Application URL"
  value       = module.ecs_blue.app_url
}

output "alb_dns_name" {
  description = "ALB DNS name"
  value       = module.ecs_blue.alb_dns_name
}

# ============================================================================
# Network Information
# ============================================================================

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "Public subnet IDs"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Private subnet IDs"
  value       = module.vpc.private_subnet_ids
}

# ============================================================================
# ECS Information
# ============================================================================

output "ecs_cluster_name" {
  description = "ECS cluster name"
  value       = module.ecs_blue.cluster_name
}

output "ecs_service_name" {
  description = "ECS service name"
  value       = module.ecs_blue.service_name
}

output "ecs_task_definition_arn" {
  description = "ECS task definition ARN"
  value       = module.ecs_blue.task_definition_arn
}

# ============================================================================
# Database Information
# ============================================================================

output "db_endpoint" {
  description = "Database endpoint"
  value       = module.database.db_instance_endpoint
  sensitive   = true
}

output "db_name" {
  description = "Database name"
  value       = module.database.db_instance_name
}

# ============================================================================
# Blue/Green Deployment Info
# ============================================================================

output "deployment_info" {
  description = "Deployment information for blue/green promotion"
  value = {
    deployment_color     = "blue"
    tenant               = var.tenant_name
    environment          = var.environment
    cluster_name         = module.ecs_blue.cluster_name
    service_name         = module.ecs_blue.service_name
    target_group_arn     = module.ecs_blue.target_group_arn
    alb_dns_name         = module.ecs_blue.alb_dns_name
    container_image      = var.container_image
    desired_count        = var.desired_count
    vpc_id               = module.vpc.vpc_id
  }
}

# ============================================================================
# Summary for easy reference
# ============================================================================

output "summary" {
  description = "Deployment summary"
  value = <<-EOT
    ========================================
    Tenant A - Production - Blue Deployment
    ========================================

    Application URL: ${module.ecs_blue.app_url}

    ECS Cluster:  ${module.ecs_blue.cluster_name}
    ECS Service:  ${module.ecs_blue.service_name}
    Desired Count: ${var.desired_count}

    Database: ${module.database.db_instance_endpoint}

    VPC: ${module.vpc.vpc_id}
    Region: ${var.aws_region}

    Next Steps:
    1. Update DNS to point to: ${module.ecs_blue.alb_dns_name}
    2. Test application at: ${module.ecs_blue.app_url}
    3. Monitor CloudWatch metrics
    4. When ready to promote, deploy to green stack
    ========================================
  EOT
}
