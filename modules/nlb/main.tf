resource "aws_eip" "this" {
  for_each = var.subnet_ids
  domain   = "vpc"
  tags     = { Name = "${var.name}-nlb-${each.key}" }
}

resource "aws_lb" "this" {
  name                             = "${var.name}-nlb"
  internal                         = false
  load_balancer_type               = "network"
  ip_address_type                  = "ipv4"
  security_groups                  = [var.security_group_id]
  enable_cross_zone_load_balancing = false

  dynamic "subnet_mapping" {
    for_each = var.subnet_ids
    content {
      subnet_id     = subnet_mapping.value
      allocation_id = aws_eip.this[subnet_mapping.key].id
    }
  }
}

locals {
  ports = { http = 80, https = 443 }
}

resource "aws_lb_target_group" "alb" {
  for_each    = local.ports
  name        = "${var.name}-nlb-${each.key}"
  port        = each.value
  protocol    = "TCP"
  target_type = "alb"
  vpc_id      = var.vpc_id
  health_check {
    protocol = "HTTP"
    port     = "80"
    path     = "/_nlb-health"
  }
}

resource "aws_lb_target_group_attachment" "alb" {
  for_each         = local.ports
  target_group_arn = aws_lb_target_group.alb[each.key].arn
  target_id        = var.alb_arn
  port             = each.value
}

resource "aws_lb_listener" "this" {
  for_each          = local.ports
  load_balancer_arn = aws_lb.this.arn
  port              = each.value
  protocol          = "TCP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.alb[each.key].arn
  }
  depends_on = [aws_lb_target_group_attachment.alb]
}
