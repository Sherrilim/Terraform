# VPC Link support is by AZ ID, not by the account-specific AZ letter.
data "aws_availability_zones" "vpc_link" {
  for_each = local.workload
  state    = "available"
  filter {
    name   = "zone-id"
    values = ["use1-az1", "use1-az2", "use1-az4", "use1-az5", "use1-az6"]
  }
}

locals {
  vpc_cidr = "10.42.0.0/16"
  subnets = var.oidc == null ? {} : {
    for index, az in slice(sort(data.aws_availability_zones.vpc_link["enabled"].names), 0, 2) : az => {
      alb      = cidrsubnet(local.vpc_cidr, 8, index)
      app      = cidrsubnet(local.vpc_cidr, 8, index + 10)
      nat      = index == 0 ? cidrsubnet(local.vpc_cidr, 8, 20) : null
      firewall = null
    }
  }
  alb_subnets = var.oidc == null ? {} : { for az in keys(local.subnets) : az => module.vpc["enabled"].subnet_ids[az].alb }
  app_subnets = var.oidc == null ? {} : { for az in keys(local.subnets) : az => module.vpc["enabled"].subnet_ids[az].app }
  nat_subnets = var.oidc == null ? {} : { for az, subnet in local.subnets : az => module.vpc["enabled"].subnet_ids[az].nat if subnet.nat != null }
}

module "vpc" {
  for_each = local.workload
  source   = "./modules/vpc"
  name     = var.name
  cidr     = local.vpc_cidr
  subnets  = local.subnets
}

module "nat" {
  for_each   = local.workload
  source     = "./modules/nat"
  name       = var.name
  subnet_ids = local.nat_subnets
  depends_on = [module.vpc]
}

resource "aws_route_table" "public" {
  for_each = local.workload
  vpc_id   = module.vpc[each.key].vpc_id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = module.vpc[each.key].igw_id
  }
}

resource "aws_route_table_association" "nat" {
  for_each       = local.nat_subnets
  subnet_id      = each.value
  route_table_id = aws_route_table.public["enabled"].id
}

resource "aws_route_table" "private" {
  for_each = local.workload
  vpc_id   = module.vpc[each.key].vpc_id
  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = one(values(module.nat[each.key].nat_ids))
  }
}

resource "aws_route_table_association" "app" {
  for_each       = local.app_subnets
  subnet_id      = each.value
  route_table_id = aws_route_table.private["enabled"].id
}

resource "aws_security_group" "web" {
  for_each = var.oidc == null ? toset([]) : toset(["link", "alb", "app"])
  name     = "${var.name}-${each.key}"
  vpc_id   = module.vpc["enabled"].vpc_id
}

locals {
  private_flows = var.oidc == null ? {} : {
    link_to_alb = { source = "link", destination = "alb", port = 80 }
    alb_to_app  = { source = "alb", destination = "app", port = local.proxy_port }
  }
}

resource "aws_vpc_security_group_ingress_rule" "private" {
  for_each                     = local.private_flows
  security_group_id            = aws_security_group.web[each.value.destination].id
  referenced_security_group_id = aws_security_group.web[each.value.source].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "private" {
  for_each                     = local.private_flows
  security_group_id            = aws_security_group.web[each.value.source].id
  referenced_security_group_id = aws_security_group.web[each.value.destination].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "https" {
  for_each          = local.workload
  security_group_id = aws_security_group.web["app"].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_lb" "web" {
  for_each                   = local.workload
  name                       = "${var.name}-lab-alb"
  internal                   = true
  load_balancer_type         = "application"
  subnets                    = values(local.alb_subnets)
  security_groups            = [aws_security_group.web["alb"].id]
  drop_invalid_header_fields = true
}

resource "aws_lb_target_group" "proxy" {
  for_each    = local.workload
  name        = "${var.name}-lab-tg"
  vpc_id      = module.vpc[each.key].vpc_id
  port        = local.proxy_port
  protocol    = "HTTP"
  target_type = "ip"
  health_check {
    path    = "/ping"
    matcher = "200"
  }
}

resource "aws_lb_listener" "web" {
  for_each          = local.workload
  load_balancer_arn = aws_lb.web[each.key].arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.proxy[each.key].arn
  }
}
