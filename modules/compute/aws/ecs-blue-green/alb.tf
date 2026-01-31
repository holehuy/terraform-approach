# Application Load Balancer Configuration
# Supports blue/green deployments with multiple target groups

# Security Group for ALB
resource "aws_security_group" "alb" {
  name_prefix = "${var.name_prefix}-alb-${var.deployment_color}-"
  description = "Security group for Application Load Balancer ${var.deployment_color}"
  vpc_id      = var.vpc_id

  ingress {
    description = "Allow HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = var.alb_ingress_cidr_blocks
  }

  ingress {
    description = "Allow HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = var.alb_ingress_cidr_blocks
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    local.common_tags,
    {
      Name = "${var.name_prefix}-alb-${var.deployment_color}"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}

# Application Load Balancer
resource "aws_lb" "app" {
  name               = "${var.name_prefix}-${var.deployment_color}"
  internal           = var.alb_internal
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = var.alb_subnet_ids

  enable_deletion_protection = var.enable_deletion_protection
  enable_http2               = true
  enable_cross_zone_load_balancing = true

  # Access logs (optional)
  dynamic "access_logs" {
    for_each = var.alb_access_logs_bucket != "" ? [1] : []
    content {
      bucket  = var.alb_access_logs_bucket
      prefix  = "${var.name_prefix}-${var.deployment_color}"
      enabled = true
    }
  }

  tags = merge(
    local.common_tags,
    {
      Name = "${var.name_prefix}-alb-${var.deployment_color}"
    }
  )
}

# Target Group for Blue/Green
resource "aws_lb_target_group" "app" {
  name_prefix = substr("${var.deployment_color}-", 0, 6)
  port        = var.container_port
  protocol    = "HTTP"
  vpc_id      = var.vpc_id
  target_type = "ip"

  # Health check configuration
  health_check {
    enabled             = true
    healthy_threshold   = var.health_check_healthy_threshold
    unhealthy_threshold = var.health_check_unhealthy_threshold
    timeout             = var.health_check_timeout
    interval            = var.health_check_interval
    path                = var.health_check_path
    matcher             = var.health_check_matcher
    protocol            = "HTTP"
  }

  # Deregistration delay
  deregistration_delay = var.deregistration_delay

  # Stickiness (optional)
  dynamic "stickiness" {
    for_each = var.enable_stickiness ? [1] : []
    content {
      type            = "lb_cookie"
      cookie_duration = var.stickiness_duration
      enabled         = true
    }
  }

  tags = merge(
    local.common_tags,
    {
      Name = "${var.name_prefix}-tg-${var.deployment_color}"
    }
  )

  lifecycle {
    create_before_destroy = true
  }
}

# ALB Listener - HTTP
resource "aws_lb_listener" "app" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  # Default action: forward to target group or redirect to HTTPS
  dynamic "default_action" {
    for_each = var.alb_certificate_arn != "" ? [1] : []
    content {
      type = "redirect"
      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = var.alb_certificate_arn == "" ? [1] : []
    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.app.arn
    }
  }

  tags = local.common_tags
}

# ALB Listener - HTTPS (optional)
resource "aws_lb_listener" "app_https" {
  count = var.alb_certificate_arn != "" ? 1 : 0

  load_balancer_arn = aws_lb.app.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = var.alb_ssl_policy
  certificate_arn   = var.alb_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app.arn
  }

  tags = local.common_tags
}

# Listener Rules (optional, for path-based routing)
resource "aws_lb_listener_rule" "custom" {
  count = length(var.listener_rules)

  listener_arn = var.alb_certificate_arn != "" ? aws_lb_listener.app_https[0].arn : aws_lb_listener.app.arn
  priority     = var.listener_rules[count.index].priority

  action {
    type             = var.listener_rules[count.index].action_type
    target_group_arn = var.listener_rules[count.index].action_type == "forward" ? aws_lb_target_group.app.arn : null

    dynamic "redirect" {
      for_each = var.listener_rules[count.index].action_type == "redirect" ? [1] : []
      content {
        host        = lookup(var.listener_rules[count.index].redirect, "host", "#{host}")
        path        = lookup(var.listener_rules[count.index].redirect, "path", "/#{path}")
        port        = lookup(var.listener_rules[count.index].redirect, "port", "#{port}")
        protocol    = lookup(var.listener_rules[count.index].redirect, "protocol", "#{protocol}")
        query       = lookup(var.listener_rules[count.index].redirect, "query", "#{query}")
        status_code = lookup(var.listener_rules[count.index].redirect, "status_code", "HTTP_301")
      }
    }

    dynamic "fixed_response" {
      for_each = var.listener_rules[count.index].action_type == "fixed-response" ? [1] : []
      content {
        content_type = lookup(var.listener_rules[count.index].fixed_response, "content_type", "text/plain")
        message_body = lookup(var.listener_rules[count.index].fixed_response, "message_body", "")
        status_code  = lookup(var.listener_rules[count.index].fixed_response, "status_code", "200")
      }
    }
  }

  dynamic "condition" {
    for_each = lookup(var.listener_rules[count.index], "path_patterns", [])
    content {
      path_pattern {
        values = condition.value
      }
    }
  }

  dynamic "condition" {
    for_each = lookup(var.listener_rules[count.index], "host_headers", [])
    content {
      host_header {
        values = condition.value
      }
    }
  }

  tags = local.common_tags
}
