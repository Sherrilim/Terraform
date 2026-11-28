variable "name" {
  type = string
}
variable "vpc_id" {
  type = string
}
variable "subnet_ids" {
  type = map(string)
  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "Provide NLB subnets in at least two AZs."
  }
}
variable "security_group_id" {
  type = string
}
variable "alb_arn" {
  type = string
}
