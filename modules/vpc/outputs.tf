output "vpc_id" {
  value = aws_vpc.this.id
}

output "igw_id" {
  value = aws_internet_gateway.this.id
}

output "subnet_ids" {
  value = { for az in keys(var.subnets) : az => { for tier, cidr in var.subnets[az] : tier => aws_subnet.this["${az}/${tier}"].id if cidr != null } }
}
