variable "name" {
  type = string
}

variable "region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = map(string)
}

variable "app_route_table_ids" {
  type = map(string)
}

variable "security_group_id" {
  type = string
}

variable "enable_cognito_api_endpoint" {
  type = bool
}
