variable "aws_region" {
  type    = string
  default = "ap-southeast-1"
}

variable "name" {
  type    = string
  default = "webapp"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,19}$", var.name)) && !endswith(var.name, "-")
    error_message = "Use 2-20 lowercase letters, digits or hyphens; start with a letter and end without a hyphen."
  }
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "subnets" {
  description = "Subnet CIDRs keyed by AZ. Define nat in exactly one AZ; omit it in the other AZs. Change AZ keys if changing region."
  type = map(object({
    alb      = string
    nlb      = optional(string)
    app      = string
    nat      = optional(string)
    firewall = string
  }))
  default = {
    ap-southeast-1a = {
      alb      = "10.0.0.0/24"
      nlb      = "10.0.40.0/24"
      app      = "10.0.10.0/24"
      nat      = "10.0.20.0/24"
      firewall = "10.0.30.0/24"
    }
    ap-southeast-1b = {
      alb      = "10.0.1.0/24"
      nlb      = "10.0.41.0/24"
      app      = "10.0.11.0/24"
      firewall = "10.0.31.0/24"
    }
  }
  validation {
    condition     = length(var.subnets) >= 2
    error_message = "An internet-facing ALB requires at least two Availability Zones."
  }
  validation {
    condition     = length([for az, config in var.subnets : az if config.nat != null]) == 1
    error_message = "Exactly one AZ must define a NAT subnet CIDR."
  }
}

variable "enable_nlb" {
  description = "Public static-IP NLB in front of an internal ALB; false exposes the ALB directly. Choose before first deployment."
  type        = bool
  default     = true
}

variable "certificate_arn" {
  description = "Existing ISSUED ACM certificate ARN in the deployment region, matching app_domain. No Route 53 validation is performed."
  type        = string
  validation {
    condition     = can(regex("^arn:[^:]+:acm:[^:]+:[0-9]{12}:certificate/.+$", var.certificate_arn))
    error_message = "Supply an ACM certificate ARN."
  }
}

variable "app_domain" {
  description = "Lowercase application FQDN managed in external DNS, e.g. app.example.com. No trailing dot."
  type        = string
}

variable "cognito_domain_prefix" {
  description = "Regionally unique Cognito hosted UI domain prefix."
  type        = string
}

variable "enable_cognito_api_endpoint" {
  description = "Create Cognito user-pool API PrivateLink endpoint (not used for ALB OAuth). Disable if unavailable in your region."
  type        = bool
  default     = true
}

variable "container_port" {
  type    = number
  default = 8080
}

variable "health_check_path" {
  type    = string
  default = "/"
}

variable "image_tag" {
  type    = string
  default = "v1"
}

variable "desired_count" {
  description = "Keep at zero on first apply, push an ECR image, then set to two or more."
  type        = number
  default     = 0
  validation {
    condition     = var.desired_count >= 0 && floor(var.desired_count) == var.desired_count
    error_message = "Desired count must be a nonnegative integer."
  }
}

variable "allowed_ingress_cidrs" {
  type    = set(string)
  default = ["0.0.0.0/0"]
}

variable "egress_tcp_ports" {
  description = "Application security-group internet egress destination TCP ports; ECS traffic bypasses Network Firewall."
  type        = set(number)
  default     = [80, 443]
  validation {
    condition     = length(setunion(var.egress_tcp_ports, toset([443]))) <= 100 && alltrue([for port in var.egress_tcp_ports : port >= 1 && port <= 65535 && floor(port) == port])
    error_message = "TCP ports must be integers from 1 to 65535; at most 100 distinct ports including 443."
  }
}

variable "log_retention_days" {
  type    = number
  default = 30
}
