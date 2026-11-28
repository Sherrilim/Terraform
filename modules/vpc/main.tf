resource "aws_vpc" "this" {
  cidr_block           = var.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = { Name = var.name }
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id
  tags   = { Name = "${var.name}-igw" }
}

locals {
  tiers = flatten([
    for az, config in var.subnets : [
      for tier, cidr in config : {
        key  = "${az}/${tier}"
        az   = az
        tier = tier
        cidr = cidr
      } if cidr != null
    ]
  ])
}

resource "aws_subnet" "this" {
  for_each                = { for subnet in local.tiers : subnet.key => subnet }
  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false
  tags = {
    Name = "${var.name}-${each.value.tier}-${each.value.az}"
    Tier = each.value.tier
  }
}
