mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b"] }
  }
}

variables {
  aws_account_id = "123456789012"
}

run "bootstrap" {
  command = plan

  assert {
    condition     = length(aws_apigatewayv2_route.web) == 0 && length(aws_lb.web) == 0 && length(aws_ecs_service.web) == 0
    error_message = "Bootstrap must not expose a workload route or create an ALB or service."
  }
}

run "external_cognito" {
  command = plan

  variables {
    desired_count = 1
    oidc = {
      issuer_url      = "https://cognito-idp.us-west-2.amazonaws.com/us-west-2_Example"
      client_id       = "exampleappclient"
      secret_arn      = "arn:aws:secretsmanager:us-east-1:123456789012:secret:example-AbCdEf"
      proxy_image_tag = "proxy-example"
    }
  }

  assert {
    condition     = aws_lb.web["enabled"].internal && aws_apigatewayv2_integration.web["enabled"].connection_type == "VPC_LINK" && !aws_ecs_service.web["enabled"].network_configuration[0].assign_public_ip
    error_message = "The API must reach an internal ALB over a VPC Link and tasks must not receive public IP addresses."
  }

  assert {
    condition     = aws_ecs_task_definition.web["enabled"].execution_role_arn == "arn:aws:iam::123456789012:role/LabRole" && one(aws_ecs_service.web["enabled"].load_balancer).container_name == "oidc-proxy"
    error_message = "ECS must use LabRole and send ALB traffic through the OIDC proxy."
  }
}
