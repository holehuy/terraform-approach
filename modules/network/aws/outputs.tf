# Network Module Outputs

# VPC
output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "vpc_arn" {
  description = "ARN of the VPC"
  value       = aws_vpc.main.arn
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC"
  value       = aws_vpc.main.cidr_block
}

output "vpc_ipv6_cidr_block" {
  description = "IPv6 CIDR block of the VPC"
  value       = try(aws_vpc.main.ipv6_cidr_block, null)
}

# Subnets
output "public_subnet_ids" {
  description = "List of public subnet IDs"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "List of private subnet IDs"
  value       = aws_subnet.private[*].id
}

output "public_subnet_cidrs" {
  description = "List of public subnet CIDR blocks"
  value       = aws_subnet.public[*].cidr_block
}

output "private_subnet_cidrs" {
  description = "List of private subnet CIDR blocks"
  value       = aws_subnet.private[*].cidr_block
}

output "availability_zones" {
  description = "List of availability zones used"
  value       = var.availability_zones
}

# Gateways
output "internet_gateway_id" {
  description = "ID of the Internet Gateway"
  value       = aws_internet_gateway.main.id
}

output "nat_gateway_ids" {
  description = "List of NAT Gateway IDs"
  value       = aws_nat_gateway.main[*].id
}

output "nat_gateway_public_ips" {
  description = "List of NAT Gateway public IPs"
  value       = aws_eip.nat[*].public_ip
}

# Route Tables
output "public_route_table_id" {
  description = "ID of the public route table"
  value       = aws_route_table.public.id
}

output "private_route_table_ids" {
  description = "List of private route table IDs"
  value       = aws_route_table.private[*].id
}

# VPC Endpoints
output "s3_endpoint_id" {
  description = "ID of the S3 VPC Endpoint"
  value       = try(aws_vpc_endpoint.s3[0].id, null)
}

# Flow Logs
output "flow_logs_id" {
  description = "ID of the VPC Flow Logs"
  value       = try(aws_flow_log.main[0].id, null)
}

output "flow_logs_log_group_name" {
  description = "CloudWatch Log Group name for VPC Flow Logs"
  value       = try(aws_cloudwatch_log_group.flow_logs[0].name, null)
}

# Convenience outputs for common use cases
output "database_subnet_group_name" {
  description = "Name for RDS subnet group (use private_subnet_ids)"
  value       = "${var.name_prefix}-db-subnet-group"
}

output "elasticache_subnet_group_name" {
  description = "Name for ElastiCache subnet group (use private_subnet_ids)"
  value       = "${var.name_prefix}-elasticache-subnet-group"
}

# Network summary
output "network_summary" {
  description = "Summary of network configuration"
  value = {
    vpc_id                = aws_vpc.main.id
    vpc_cidr              = aws_vpc.main.cidr_block
    availability_zones    = var.availability_zones
    public_subnets_count  = length(aws_subnet.public)
    private_subnets_count = length(aws_subnet.private)
    nat_gateways_count    = length(aws_nat_gateway.main)
    nat_gateway_mode      = var.single_nat_gateway ? "single (cost-optimized)" : "multi-az (HA)"
    flow_logs_enabled     = var.enable_flow_logs
    ipv6_enabled          = var.enable_ipv6
  }
}
