resource "aws_ecs_cluster" "web" {
  for_each = local.workload
  name     = "${var.name}-lab"
}

resource "aws_cloudwatch_log_group" "web" {
  for_each          = local.workload
  name              = "/ecs/${var.name}-lab"
  retention_in_days = 7
}

resource "aws_ecs_task_definition" "web" {
  for_each                 = local.workload
  family                   = "${var.name}-lab"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = local.lab_role_arn
  task_role_arn            = local.lab_role_arn
  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "app"
      image     = "${module.ecr.repository_url}:${var.app_image_tag}"
      essential = true
      environment = [
        {
          name  = "ALLOWED_HOSTS"
          value = "${trimprefix(aws_apigatewayv2_api.web.api_endpoint, "https://")},localhost,127.0.0.1"
        }
      ]
      secrets = [
        {
          name      = "SECRET_KEY"
          valueFrom = "${each.value.secret_arn}:django_secret_key::"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.web[each.key].name
          awslogs-region        = "us-east-1"
          awslogs-stream-prefix = "app"
        }
      }
    },
    {
      name      = "oidc-proxy"
      image     = "${module.ecr.repository_url}:${each.value.proxy_image_tag}"
      essential = true
      dependsOn = [{ containerName = "app", condition = "START" }]
      portMappings = [
        { containerPort = local.proxy_port, protocol = "tcp" }
      ]
      environment = [
        { name = "OAUTH2_PROXY_PROVIDER", value = "oidc" },
        { name = "OAUTH2_PROXY_OIDC_ISSUER_URL", value = each.value.issuer_url },
        { name = "OAUTH2_PROXY_CLIENT_ID", value = each.value.client_id },
        { name = "OAUTH2_PROXY_REDIRECT_URL", value = local.callback_url },
        { name = "OAUTH2_PROXY_HTTP_ADDRESS", value = "0.0.0.0:${local.proxy_port}" },
        { name = "OAUTH2_PROXY_UPSTREAMS", value = "http://127.0.0.1:${var.container_port}/" },
        { name = "OAUTH2_PROXY_CODE_CHALLENGE_METHOD", value = "S256" },
        { name = "OAUTH2_PROXY_SCOPE", value = "openid email" },
        # Use a dedicated user pool with self-registration disabled.
        { name = "OAUTH2_PROXY_EMAIL_DOMAINS", value = "*" },
        { name = "OAUTH2_PROXY_SKIP_PROVIDER_BUTTON", value = "true" },
        { name = "OAUTH2_PROXY_COOKIE_NAME", value = "__Host-lab_session" },
        { name = "OAUTH2_PROXY_COOKIE_SECURE", value = "true" },
        { name = "OAUTH2_PROXY_COOKIE_SAMESITE", value = "lax" },
        { name = "OAUTH2_PROXY_COOKIE_EXPIRE", value = "1h" },
        { name = "OAUTH2_PROXY_SESSION_COOKIE_MINIMAL", value = "true" },
        { name = "OAUTH2_PROXY_REQUEST_LOGGING", value = "false" },
        { name = "OAUTH2_PROXY_SILENCE_PING_LOGGING", value = "true" }
      ]
      secrets = [
        { name = "OAUTH2_PROXY_CLIENT_SECRET", valueFrom = "${each.value.secret_arn}:client_secret::" },
        { name = "OAUTH2_PROXY_COOKIE_SECRET", valueFrom = "${each.value.secret_arn}:cookie_secret::" }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.web[each.key].name
          awslogs-region        = "us-east-1"
          awslogs-stream-prefix = "proxy"
        }
      }
    }
  ])
}

resource "aws_ecs_service" "web" {
  for_each                          = local.workload
  name                              = "${var.name}-lab"
  cluster                           = aws_ecs_cluster.web[each.key].id
  task_definition                   = aws_ecs_task_definition.web[each.key].arn
  desired_count                     = var.desired_count
  launch_type                       = "FARGATE"
  platform_version                  = "1.4.0"
  health_check_grace_period_seconds = 60
  wait_for_steady_state             = true
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }
  network_configuration {
    subnets          = values(local.app_subnets)
    security_groups  = [aws_security_group.web["app"].id]
    assign_public_ip = false
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.proxy[each.key].arn
    container_name   = "oidc-proxy"
    container_port   = local.proxy_port
  }
  depends_on = [
    aws_lb_listener.web,
    aws_route_table_association.app,
    aws_route_table_association.nat,
    aws_vpc_security_group_egress_rule.https,
    aws_vpc_security_group_egress_rule.private,
    aws_vpc_security_group_ingress_rule.private,
  ]
}
