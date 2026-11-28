locals {
  subnets = { for az, config in var.subnets : az => merge(config, {
    nlb = var.enable_nlb ? config.nlb : null
  }) }
  azs            = keys(local.subnets)
  nlb_subnets    = { for az, config in local.subnets : az => module.vpc.subnet_ids[az].nlb if config.nlb != null }
  alb_subnets    = { for az in local.azs : az => module.vpc.subnet_ids[az].alb }
  app_subnets    = { for az in local.azs : az => module.vpc.subnet_ids[az].app }
  nat_subnets    = { for az, config in var.subnets : az => module.vpc.subnet_ids[az].nat if config.nat != null }
  firewall_subnets = { for az in local.azs : az => module.vpc.subnet_ids[az].firewall }
}

module "vpc" {
  source  = "./modules/vpc"
  name    = var.name
  cidr    = var.vpc_cidr
  subnets = local.subnets
}

module "nat" {
  source     = "./modules/nat"
  name       = var.name
  subnet_ids = local.nat_subnets
  depends_on = [module.vpc]
}

module "firewall" {
  source             = "./modules/network-firewall"
  name               = var.name
  vpc_id             = module.vpc.vpc_id
  subnet_ids         = local.firewall_subnets
  allowed_tcp_ports  = toset([80, 443])
  log_retention_days = var.log_retention_days
}

module "routing" {
  source                = "./modules/routing"
  name                  = var.name
  vpc_id                = module.vpc.vpc_id
  igw_id                = module.vpc.igw_id
  subnets               = local.subnets
  enable_nlb            = var.enable_nlb
  subnet_ids            = module.vpc.subnet_ids
  nat_ids               = module.nat.nat_ids
  firewall_endpoint_ids = module.firewall.endpoint_ids
}

module "security" {
  source           = "./modules/security-groups"
  name             = var.name
  vpc_id           = module.vpc.vpc_id
  container_port   = var.container_port
  ingress_cidrs    = var.allowed_ingress_cidrs
  egress_tcp_ports = var.egress_tcp_ports
  enable_nlb       = var.enable_nlb
}

module "endpoints" {
  source                      = "./modules/endpoints"
  name                        = var.name
  region                      = var.aws_region
  vpc_id                      = module.vpc.vpc_id
  subnet_ids                  = local.app_subnets
  app_route_table_ids         = module.routing.app_route_table_ids
  security_group_id           = module.security.endpoints_id
  enable_cognito_api_endpoint = var.enable_cognito_api_endpoint
  depends_on                  = [module.routing, module.security]
}

module "ecr" {
  source = "./modules/ecr"
  name   = var.name
}

module "cognito" {
  source        = "./modules/cognito"
  name          = var.name
  app_domain    = var.app_domain
  domain_prefix = var.cognito_domain_prefix
}

module "alb" {
  source                = "./modules/alb"
  name                  = var.name
  vpc_id                = module.vpc.vpc_id
  subnet_ids            = local.alb_subnets
  security_group_id     = module.security.alb_id
  container_port        = var.container_port
  health_check_path     = var.health_check_path
  certificate_arn       = var.certificate_arn
  internal              = var.enable_nlb
  cognito_user_pool_arn = module.cognito.user_pool_arn
  cognito_client_id     = module.cognito.client_id
  cognito_domain        = module.cognito.domain
  depends_on            = [module.routing, module.security]
}

module "nlb" {
  count             = var.enable_nlb ? 1 : 0
  source            = "./modules/nlb"
  name              = var.name
  vpc_id            = module.vpc.vpc_id
  subnet_ids        = local.nlb_subnets
  security_group_id = module.security.nlb_id
  alb_arn           = module.alb.arn
  depends_on        = [module.alb, module.routing, module.security]
}

module "ecs" {
  source             = "./modules/ecs"
  name               = var.name
  region             = var.aws_region
  subnet_ids         = local.app_subnets
  security_group_id  = module.security.app_id
  target_group_arn   = module.alb.target_group_arn
  container_port     = var.container_port
  repository_url     = module.ecr.repository_url
  repository_arn     = module.ecr.repository_arn
  image_tag          = var.image_tag
  desired_count      = var.desired_count
  log_retention_days = var.log_retention_days
  depends_on         = [module.alb, module.endpoints]
}

resource "terraform_data" "network_configuration" {
  lifecycle {
    precondition {
      condition     = !var.enable_nlb || alltrue([for az, config in var.subnets : config.nlb != null])
      error_message = "When enable_nlb is true, every ALB AZ must define a dedicated NLB subnet CIDR."
    }
    precondition {
      condition     = split(":", var.certificate_arn)[3] == var.aws_region
      error_message = "ACM certificate region must match aws_region."
    }
  }
}
