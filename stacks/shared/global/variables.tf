# Variables for Shared/Global Stack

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

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "terraform-platform"
}

variable "owner_email" {
  description = "Email of the infrastructure owner"
  type        = string
  default     = "devops@example.com"
}
