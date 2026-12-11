# Escenario 2-3 · Multicloud (AWS + OCI Frankfurt) en cuenta AWS propia.
module "plataforma" {
  source = "../modules/plataforma"
  providers = {
    aws.virginia = aws.virginia
    aws.oregon   = aws.oregon
    cloudflare   = cloudflare
  }

  domain_name            = var.domain_name
  aws_subdomain_prefix   = var.aws_subdomain_prefix
  environment            = var.environment
  db_password            = var.db_password
  headscale_image        = var.headscale_image
  nat_por_az             = var.nat_por_az
  dr_activo              = var.dr_activo
  cognito_replica        = var.dr_activo && var.cognito_replica
  dr_retencion_dias      = var.dr_retencion_dias
  db_aurora              = var.db_aurora
  db_aurora_version      = var.db_aurora_version
  db_acu_min             = var.db_acu_min
  db_acu_max             = var.db_acu_max
  db_snapshot_identifier = var.db_snapshot_identifier
  aws_exit_instance_type = var.aws_exit_instance_type
  ssh_key_name           = var.ssh_key_name
  budget_alert_email     = var.budget_alert_email
  monthly_budget_usd     = var.monthly_budget_usd
}

data "aws_caller_identity" "current" {
  provider = aws.virginia
}

# Ubicación 3: Europa / Frankfurt (Oracle Cloud Always Free)
module "exit_oci" {
  source    = "../modules/oci-exit-node"
  providers = { aws = aws.virginia, oci = oci }

  node_count           = var.oci_node_count
  environment          = var.environment
  location_slug        = var.oci_location_slug
  domain_name          = module.plataforma.aws_subdomain
  ssm_param_name       = module.plataforma.ssm_authkey_param_name
  ssm_param_arn        = module.plataforma.ssm_authkey_param_arn
  ssm_region           = "us-east-1"
  oci_compartment_id   = var.oci_compartment_id
  oci_public_subnet_id = var.oci_public_subnet_id
  oci_ad_name          = var.oci_ad_name
  shape                = var.oci_shape
}

# Simulación de LL-1, LL-2 y LP con grupos y usuarios IAM
module "iam_accounts" {
  source                = "../modules/aws-iam-accounts"
  providers             = { aws = aws.virginia }
  environment           = var.environment
  audit_logs_bucket_arn = module.plataforma.audit_logs_bucket_arn
}
