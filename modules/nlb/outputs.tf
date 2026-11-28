output "dns_name" {
  value = aws_lb.this.dns_name
}
output "public_ips" {
  value = { for az, eip in aws_eip.this : az => eip.public_ip }
}
output "arn" {
  value = aws_lb.this.arn
}
