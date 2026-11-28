variable "name" {
  type = string
}

variable "cidr" {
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
