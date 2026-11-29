variable "aws_account_id" {
  description = "Authorized Learner Lab account ID, as reported by STS in lab CloudShell."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Supply the 12-digit Learner Lab account ID."
  }
}

variable "name" {
  type    = string
  default = "sherri-lab"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,18}[a-z0-9]$", var.name))
    error_message = "Use 2–20 lowercase letters, digits, or hyphens, starting with a letter and not ending in a hyphen."
  }
}

variable "container_port" {
  type    = number
  default = 8080
  validation {
    condition     = floor(var.container_port) == var.container_port && var.container_port >= 1 && var.container_port <= 65535 && var.container_port != 4180
    error_message = "Supply a valid application port other than 4180, which is reserved for the OIDC proxy."
  }
}

variable "app_image_tag" {
  type    = string
  default = "app-v1"
}

variable "desired_count" {
  description = "Keep at zero until both images and Cognito configuration are ready."
  type        = number
  default     = 0
  validation {
    condition     = var.desired_count >= 0 && floor(var.desired_count) == var.desired_count
    error_message = "Supply a nonnegative integer."
  }
}

variable "oidc" {
  description = "External Cognito app client and lab Secrets Manager reference. Null during bootstrap. Do not supply secret values to Terraform."
  type = object({
    issuer_url      = string
    client_id       = string
    secret_arn      = string
    proxy_image_tag = string
  })
  default = null
  validation {
    condition = var.oidc == null ? true : (
      can(regex("^https://cognito-idp\\.[a-z0-9-]+\\.amazonaws\\.com/[a-z0-9-]+_[A-Za-z0-9]+$", var.oidc.issuer_url)) &&
      can(regex("^[a-z0-9]+$", var.oidc.client_id)) &&
      can(regex("^arn:aws:secretsmanager:us-east-1:[0-9]{12}:secret:[^:]+$", var.oidc.secret_arn)) &&
      length(trimspace(var.oidc.proxy_image_tag)) > 0 && var.oidc.proxy_image_tag != "latest"
    )
    error_message = "Supply a Cognito issuer URL, app client ID, lab Secrets Manager ARN, and a pinned proxy image tag."
  }
}
