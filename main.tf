locals {
  workload     = var.oidc == null ? {} : { enabled = var.oidc }
  callback_url = "${aws_apigatewayv2_api.web.api_endpoint}/oauth2/callback"
  proxy_port   = 4180
  lab_role_arn = "arn:aws:iam::${var.aws_account_id}:role/LabRole"
}

resource "terraform_data" "configuration" {
  lifecycle {
    precondition {
      condition     = var.oidc != null || var.desired_count == 0
      error_message = "Configure OIDC before starting ECS tasks."
    }
    precondition {
      condition = var.oidc == null ? true : (
        split(":", var.oidc.secret_arn)[4] == var.aws_account_id && var.oidc.proxy_image_tag != var.app_image_tag
      )
      error_message = "The secret must be in the lab account, and the app and proxy image tags must differ."
    }
  }
}

resource "aws_apigatewayv2_api" "web" {
  name          = var.name
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.web.id
  name        = "$default"
  auto_deploy = true
}

module "ecr" {
  source = "./modules/ecr"
  name   = var.name
}

resource "aws_apigatewayv2_vpc_link" "web" {
  for_each           = local.workload
  name               = var.name
  subnet_ids         = values(local.alb_subnets)
  security_group_ids = [aws_security_group.web["link"].id]
}

resource "aws_apigatewayv2_integration" "web" {
  for_each               = local.workload
  api_id                 = aws_apigatewayv2_api.web.id
  integration_type       = "HTTP_PROXY"
  integration_method     = "ANY"
  integration_uri        = aws_lb_listener.web[each.key].arn
  connection_type        = "VPC_LINK"
  connection_id          = aws_apigatewayv2_vpc_link.web[each.key].id
  payload_format_version = "1.0"
  request_parameters     = { "overwrite:path" = "$request.path" }
}

resource "aws_apigatewayv2_route" "web" {
  for_each  = local.workload
  api_id    = aws_apigatewayv2_api.web.id
  route_key = "$default"
  target    = "integrations/${aws_apigatewayv2_integration.web[each.key].id}"
}
