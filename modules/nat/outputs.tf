output "nat_ids" {
  value = { for az, nat in aws_nat_gateway.this : az => nat.id }
}

output "public_ips" {
  value = { for az, eip in aws_eip.this : az => eip.public_ip }
}
