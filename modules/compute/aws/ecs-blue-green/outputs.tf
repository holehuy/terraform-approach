# ECS Blue/Green Module Outputs

# ECS Cluster
output "cluster_id" {
  description = "ID of the ECS cluster"
  value       = aws_ecs_cluster.main.id
}

output "cluster_name" {
  description = "Name of the ECS cluster"
  value       = aws_ecs_cluster.main.name
}

output "cluster_arn" {
  description = "ARN of the ECS cluster"
  value       = aws_ecs_cluster.main.arn
}

# ECS Service
output "service_id" {
  description = "ID of the ECS service"
  value       = aws_ecs_service.app.id
}

output "service_name" {
  description = "Name of the ECS service"
  value       = aws_ecs_service.app.name
}

output "task_definition_arn" {
  description = "ARN of the task definition"
  value       = aws_ecs_task_definition.app.arn
}

output "task_definition_family" {
  description = "Family of the task definition"
  value       = aws_ecs_task_definition.app.family
}

# Application Load Balancer
output "alb_id" {
  description = "ID of the Application Load Balancer"
  value       = aws_lb.app.id
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = aws_lb.app.arn
}

output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = aws_lb.app.dns_name
}

output "alb_zone_id" {
  description = "Zone ID of the Application Load Balancer"
  value       = aws_lb.app.zone_id
}

output "alb_security_group_id" {
  description = "Security group ID of the ALB"
  value       = aws_security_group.alb.id
}

# Target Group
output "target_group_arn" {
  description = "ARN of the target group"
  value       = aws_lb_target_group.app.arn
}

output "target_group_name" {
  description = "Name of the target group"
  value       = aws_lb_target_group.app.name
}

# Listeners
output "listener_http_arn" {
  description = "ARN of the HTTP listener"
  value       = aws_lb_listener.app.arn
}

output "listener_https_arn" {
  description = "ARN of the HTTPS listener"
  value       = try(aws_lb_listener.app_https[0].arn, null)
}

# Security Groups
output "ecs_security_group_id" {
  description = "Security group ID for ECS tasks"
  value       = aws_security_group.ecs_tasks.id
}

# IAM Roles
output "task_execution_role_arn" {
  description = "ARN of the task execution IAM role"
  value       = aws_iam_role.ecs_execution.arn
}

output "task_role_arn" {
  description = "ARN of the task IAM role"
  value       = aws_iam_role.ecs_task.arn
}

# CloudWatch
output "log_group_name" {
  description = "Name of the CloudWatch log group"
  value       = aws_cloudwatch_log_group.app.name
}

output "log_group_arn" {
  description = "ARN of the CloudWatch log group"
  value       = aws_cloudwatch_log_group.app.arn
}

# Auto Scaling
output "autoscaling_target_id" {
  description = "ID of the auto-scaling target"
  value       = try(aws_appautoscaling_target.ecs[0].id, null)
}

# Blue/Green Deployment Info
output "deployment_info" {
  description = "Information about this deployment"
  value = {
    deployment_color = var.deployment_color
    cluster_name     = aws_ecs_cluster.main.name
    service_name     = aws_ecs_service.app.name
    alb_dns_name     = aws_lb.app.dns_name
    target_group_arn = aws_lb_target_group.app.arn
    desired_count    = var.desired_count
    container_image  = var.container_image
  }
}

# URLs
output "app_url" {
  description = "Application URL (HTTP or HTTPS)"
  value       = var.alb_certificate_arn != "" ? "https://${aws_lb.app.dns_name}" : "http://${aws_lb.app.dns_name}"
}
