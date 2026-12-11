# Plataforma común a los dos escenarios (DNS, identidad, logs, control plane, exit nodes AWS y panel).
# Los dos escenarios llaman a este módulo con el mismo nombre ("plataforma"), así el estado del
# escenario 1 se puede reutilizar en el 2-3 sin recrear la infraestructura.

locals {
  aws_subdomain = "${var.aws_subdomain_prefix}.${var.domain_name}"
  vpn_fqdn      = var.vpn_host == "" ? local.aws_subdomain : "${var.vpn_host}.${local.aws_subdomain}"
}

# Delegación DNS: Cloudflare (dominio raíz) -> Route 53 (<prefijo>.<dominio>)
module "dns_delegation" {
  source               = "../dns-delegation"
  providers            = { aws = aws.virginia, cloudflare = cloudflare }
  root_domain          = var.domain_name
  aws_subdomain_prefix = var.aws_subdomain_prefix
}

module "shared" {
  source          = "../aws-shared"
  providers       = { aws = aws.virginia }
  domain_name     = local.aws_subdomain
  vpn_fqdn        = local.vpn_fqdn
  environment     = var.environment
  route53_zone_id = module.dns_delegation.route53_zone_id

  managed_login_version = var.cognito_replica ? 2 : 1
}

# Pre-auth key de los exit nodes. Headscale la sobrescribe; al hacer destroy desaparece.
resource "aws_ssm_parameter" "authkey" {
  provider  = aws.virginia
  name      = "/z3nvpn/${var.environment}/headscale_authkey"
  type      = "SecureString"
  value     = "pendiente"
  overwrite = true # puede quedar de un despliegue antiguo

  lifecycle {
    ignore_changes = [value]
  }
}

# DR: copia en us-west-2 de la clave de identidad de Headscale. La escribe el contenedor
resource "aws_ssm_parameter" "noise_copia" {
  count     = var.dr_activo ? 1 : 0
  provider  = aws.oregon
  name      = "/z3nvpn/${var.environment}/noise_private_key"
  type      = "SecureString"
  value     = "pendiente"
  overwrite = true

  lifecycle {
    ignore_changes = [value]
  }
}

# DR: copias de la base de datos cada hora, duplicadas en us-west-2
module "copias" {
  source         = "../aws-dr-copias"
  count          = var.dr_activo ? 1 : 0
  providers      = { aws = aws.virginia, aws.dr = aws.oregon }
  environment    = var.environment
  db_arn         = module.control_plane.db_arn
  retencion_dias = var.dr_retencion_dias
}

module "control_plane" {
  source                 = "../aws-control-plane"
  providers              = { aws = aws.virginia }
  domain_name            = local.aws_subdomain
  vpn_fqdn               = local.vpn_fqdn
  environment            = var.environment
  acm_cert_arn           = module.shared.acm_cert_arn
  cognito_issuer_url     = local.cognito_issuer_url
  cognito_client_id      = module.shared.cognito_client_id
  cognito_client_secret  = module.shared.cognito_client_secret
  db_password            = var.db_password
  db_instance_class      = var.db_instance_class
  nat_por_az             = var.nat_por_az
  db_aurora              = var.db_aurora
  db_aurora_version      = var.db_aurora_version
  db_acu_min             = var.db_acu_min
  db_acu_max             = var.db_acu_max
  db_snapshot_identifier = var.db_snapshot_identifier
  headscale_image        = var.headscale_image
  audit_logs_bucket_id   = module.shared.audit_logs_bucket_id
  audit_logs_bucket_arn  = module.shared.audit_logs_bucket_arn
  lab_role_name          = var.lab_role_name
  ssm_authkey_param_name = aws_ssm_parameter.authkey.name
  ssm_authkey_param_arn  = aws_ssm_parameter.authkey.arn

  clave_noise_copia_region = var.dr_activo ? "us-west-2" : null
  clave_noise_copia_nombre = var.dr_activo ? aws_ssm_parameter.noise_copia[0].name : null
  clave_noise_copia_arn    = var.dr_activo ? aws_ssm_parameter.noise_copia[0].arn : null
}

# Ubicación 1: Virginia
module "exit_virginia" {
  source                = "../aws-regional-exit"
  providers             = { aws = aws.virginia }
  environment           = var.environment
  location_slug         = "us-virginia"
  vpc_cidr              = "10.10.0.0/16"
  domain_name           = local.aws_subdomain
  servidor_url          = var.vpn_host == "vpn" ? null : "https://${local.vpn_fqdn}"
  ssm_param_name        = aws_ssm_parameter.authkey.name
  ssm_param_arn         = aws_ssm_parameter.authkey.arn
  ssm_region            = "us-east-1"
  instance_type         = var.aws_exit_instance_type
  instance_profile_name = var.lab_instance_profile_name
  ssh_key_name          = var.ssh_key_name
  audit_logs_bucket_arn = module.shared.audit_logs_bucket_arn
}

# Ubicación 2: Oregon
module "exit_oregon" {
  source                = "../aws-regional-exit"
  providers             = { aws = aws.oregon }
  environment           = var.environment
  location_slug         = "us-oregon"
  vpc_cidr              = "10.20.0.0/16"
  domain_name           = local.aws_subdomain
  servidor_url          = var.vpn_host == "vpn" ? null : "https://${local.vpn_fqdn}"
  ssm_param_name        = aws_ssm_parameter.authkey.name
  ssm_param_arn         = aws_ssm_parameter.authkey.arn
  ssm_region            = "us-east-1"
  instance_type         = var.aws_exit_instance_type
  instance_profile_name = var.lab_instance_profile_name
  ssh_key_name          = var.ssh_key_name
  audit_logs_bucket_arn = module.shared.audit_logs_bucket_arn
}

# Dirección de la VPN -> NLB de Headscale
resource "aws_route53_record" "headscale_dns" {
  provider = aws.virginia
  zone_id  = module.dns_delegation.route53_zone_id
  name     = local.vpn_fqdn
  type     = "A"

  alias {
    name                   = module.control_plane.nlb_dns_name
    zone_id                = module.control_plane.nlb_zone_id
    evaluate_target_health = true
  }
}

module "observability" {
  source                  = "../aws-observability"
  providers               = { aws = aws.virginia }
  environment             = var.environment
  ecs_cluster_name        = module.control_plane.ecs_cluster_name
  ecs_service_name        = module.control_plane.ecs_service_name
  rds_instance_id         = module.control_plane.rds_instance_id
  db_aurora               = var.db_aurora
  nlb_arn_suffix          = module.control_plane.nlb_arn_suffix
  target_group_arn_suffix = module.control_plane.target_group_arn_suffix
  virginia_asg_name       = module.exit_virginia.asg_name
  oregon_asg_name         = module.exit_oregon.asg_name
  budget_alert_email      = var.budget_alert_email
  monthly_budget_usd      = var.monthly_budget_usd
}

# DR: usuarios y contraseñas de Cognito replicados en us-west-2
module "cognito_replica" {
  source               = "../aws-cognito-replica"
  count                = var.cognito_replica ? 1 : 0
  providers            = { aws = aws.virginia, aws.dr = aws.oregon }
  environment          = var.environment
  user_pool_id         = module.shared.cognito_user_pool_id
  user_pool_modificado = module.shared.cognito_user_pool_modificado
  dominio              = module.shared.cognito_domain
  client_id            = module.shared.cognito_client_id
}

locals {
  cognito_issuer_url = var.cognito_replica ? module.cognito_replica[0].issuer_url : module.shared.cognito_issuer_url
}
