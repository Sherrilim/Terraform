locals {
  tiers = flatten([for az, config in var.subnets : [
    for tier, cidr in config : { key = "${az}/${tier}", az = az, tier = tier } if cidr != null
  ]])
  protected = { for item in local.tiers : item.key => item if item.tier == (var.enable_nlb ? "nlb" : "alb") }
}

# Edge association intercepts inbound traffic only for the public ingress tier.
# NAT return traffic uses the implicit VPC-local route and bypasses the firewall.
resource "aws_route_table" "igw" {
  vpc_id = var.vpc_id
  tags   = { Name = "${var.name}-igw-edge" }
}

resource "aws_route" "igw_to_firewall" {
  for_each               = local.protected
  route_table_id         = aws_route_table.igw.id
  destination_cidr_block = var.subnets[each.value.az][each.value.tier]
  vpc_endpoint_id        = var.firewall_endpoint_ids[each.value.az]
}

resource "aws_route_table_association" "igw" {
  gateway_id     = var.igw_id
  route_table_id = aws_route_table.igw.id
  depends_on     = [aws_route.igw_to_firewall]
}

# Explicit separate tables for each existing subnet and AZ.
resource "aws_route_table" "subnet" {
  for_each = { for item in local.tiers : item.key => item }
  vpc_id   = var.vpc_id
  tags     = { Name = "${var.name}-${each.value.tier}-${each.value.az}-rt" }
}

resource "aws_route_table_association" "subnet" {
  for_each       = aws_route_table.subnet
  subnet_id      = var.subnet_ids[split("/", each.key)[0]][split("/", each.key)[1]]
  route_table_id = each.value.id
}

resource "aws_route" "firewall_to_igw" {
  for_each               = var.subnets
  route_table_id         = aws_route_table.subnet["${each.key}/firewall"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = var.igw_id
}

resource "aws_route" "public_to_firewall" {
  for_each               = local.protected
  route_table_id         = aws_route_table.subnet[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  vpc_endpoint_id        = var.firewall_endpoint_ids[each.value.az]
}

# The NAT public subnet routes directly to the IGW, not the firewall.
resource "aws_route" "nat_to_igw" {
  for_each               = { for item in local.tiers : item.key => item if item.tier == "nat" }
  route_table_id         = aws_route_table.subnet[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = var.igw_id
}

# Both ECS subnets share one zonal public NAT gateway.
resource "aws_route" "app_to_nat" {
  for_each               = var.subnets
  route_table_id         = aws_route_table.subnet["${each.key}/app"].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = one(values(var.nat_ids))
}

# Internal ALB needs IPv4 egress for Cognito token/userinfo calls.
resource "aws_route" "internal_alb_to_nat" {
  for_each               = var.enable_nlb ? var.subnets : {}
  route_table_id         = aws_route_table.subnet["${each.key}/alb"].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = one(values(var.nat_ids))
}
