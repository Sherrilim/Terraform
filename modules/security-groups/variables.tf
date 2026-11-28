variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "container_port" {
  type = number
}

variable "ingress_cidrs" {
  type = set(string)
}

variable "egress_tcp_ports" {
  type = set(number)
}

variable "enable_nlb" {
  type = bool
}
