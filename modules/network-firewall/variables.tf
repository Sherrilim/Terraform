variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = map(string)
}

variable "allowed_tcp_ports" {
  type = set(number)
}

variable "log_retention_days" {
  type = number
}
