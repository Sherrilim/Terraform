resource "aws_security_group" "alb" {
  name        = "${var.name}-alb"
  description = "Application Load Balancer"
  vpc_id      = var.vpc_id
}

resource "aws_security_group" "app" {
  name        = "${var.name}-ecs"
  description = "Private ECS tasks"
  vpc_id      = var.vpc_id
}

resource "aws_security_group" "endpoints" {
  name        = "${var.name}-vpce"
  description = "PrivateLink HTTPS from ECS"
  vpc_id      = var.vpc_id
}

locals {
  ingress = { for pair in setproduct(var.ingress_cidrs, toset([80, 443])) : "${pair[0]}-${pair[1]}" => { cidr = pair[0], port = pair[1] } }
}

resource "aws_vpc_security_group_ingress_rule" "alb_web" {
  for_each          = var.enable_nlb ? {} : local.ingress
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "alb_app" {
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = var.container_port
  to_port                      = var.container_port
}

resource "aws_vpc_security_group_egress_rule" "alb_cognito" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "app_alb" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = var.container_port
  to_port                      = var.container_port
}

resource "aws_vpc_security_group_egress_rule" "app_web" {
  for_each          = { for port in setunion(var.egress_tcp_ports, toset([443])) : tostring(port) => port }
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
}

resource "aws_vpc_security_group_ingress_rule" "endpoint_app" {
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}
# Security groups are stateful; response packets do not need reverse rules.

resource "aws_security_group" "nlb" {
  count       = var.enable_nlb ? 1 : 0
  name        = "${var.name}-nlb"
  description = "Public ingress NLB"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "nlb_web" {
  for_each          = var.enable_nlb ? local.ingress : {}
  security_group_id = aws_security_group.nlb[0].id
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_ingress_rule" "alb_nlb" {
  for_each                     = var.enable_nlb ? toset(["80", "443"]) : toset([])
  security_group_id            = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.nlb[0].id
  ip_protocol                  = "tcp"
  from_port                    = tonumber(each.key)
  to_port                      = tonumber(each.key)
}

resource "aws_vpc_security_group_egress_rule" "nlb_alb" {
  for_each                     = var.enable_nlb ? toset(["80", "443"]) : toset([])
  security_group_id            = aws_security_group.nlb[0].id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = tonumber(each.key)
  to_port                      = tonumber(each.key)
}
