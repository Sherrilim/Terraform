output "application_url" {
  value = "https://${var.app_domain}"
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "subnet_ids" {
  value = module.vpc.subnet_ids
}

output "nat_public_ips" {
  value = module.nat.public_ips
}

output "firewall_arn" {
  value = module.firewall.firewall_arn
}

output "firewall_endpoint_ids" {
  value = module.firewall.endpoint_ids
}

output "route_table_ids" {
  value = module.routing.subnet_route_table_ids
}

output "igw_route_table_id" {
  value = module.routing.igw_route_table_id
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

output "ecs_cluster_name" {
  value = module.ecs.cluster_name
}

output "ecs_service_name" {
  value = module.ecs.service_name
}

output "cognito_user_pool_id" {
  value = module.cognito.user_pool_id
}

output "cognito_client_id" {
  value = module.cognito.client_id
}

output "interface_endpoint_ids" {
  value = module.endpoints.interface_ids
}

output "s3_endpoint_id" {
  value = module.endpoints.s3_id
}

output "alb_dns_name" {
  value = module.alb.dns_name
}

output "ingress_dns_name" {
  description = "External DNS CNAME target; DNS record is not created by Terraform."
  value       = var.enable_nlb ? module.nlb[0].dns_name : module.alb.dns_name
}

output "nlb_public_ips" {
  description = "Static public IPv4 addresses by AZ for external DNS A records or allowlisting."
  value       = var.enable_nlb ? module.nlb[0].public_ips : {}
}

output "external_dns_record" {
  value = {
    name  = var.app_domain
    type  = "CNAME"
    value = var.enable_nlb ? module.nlb[0].dns_name : module.alb.dns_name
  }
}
