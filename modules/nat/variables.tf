variable "name" {
  type = string
}

variable "subnet_ids" {
  type = map(string)
  validation {
    condition     = length(var.subnet_ids) == 1
    error_message = "Exactly one NAT subnet is required."
  }
}
