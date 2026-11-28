variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "igw_id" {
  type = string
}

variable "subnets" {
  type = map(object({
    alb      = string
    nlb      = optional(string)
    app      = string
    nat      = optional(string)
    firewall = string
  }))
}

variable "subnet_ids" {
  type = map(map(string))
}

variable "nat_ids" {
  type = map(string)
  validation {
    condition     = length(var.nat_ids) == 1
    error_message = "Exactly one shared NAT gateway is required."
  }
}

variable "firewall_endpoint_ids" {
  type = map(string)
}

variable "enable_nlb" {
  type = bool
}
