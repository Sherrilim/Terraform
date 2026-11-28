output "alb_id" {
  value = aws_security_group.alb.id
}

output "app_id" {
  value = aws_security_group.app.id
}

output "endpoints_id" {
  value = aws_security_group.endpoints.id
}

output "nlb_id" {
  value = try(aws_security_group.nlb[0].id, null)
}
