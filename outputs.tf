output "application_url" {
  value = aws_apigatewayv2_api.web.api_endpoint
}

output "cognito_callback_url" {
  value = local.callback_url
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}
