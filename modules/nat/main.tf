resource "aws_eip" "this" {
  for_each = var.subnet_ids
  domain   = "vpc"
  tags     = { Name = "${var.name}-nat-${each.key}" }
}

resource "aws_nat_gateway" "this" {
  for_each          = var.subnet_ids
  allocation_id     = aws_eip.this[each.key].id
  subnet_id         = each.value
  connectivity_type = "public"
  tags              = { Name = "${var.name}-nat-${each.key}" }
}
