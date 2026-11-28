variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "subnet_ids" {
  type = map(string)
}

variable "security_group_id" {
  type = string
}

variable "target_group_arn" {
  type = string
}

variable "container_port" {
  type = number
}

variable "repository_url" {
  type = string
}

variable "repository_arn" {
  type = string
}

variable "image_tag" {
  type = string
}

variable "desired_count" {
  type = number
}

variable "log_retention_days" {
  type = number
}
