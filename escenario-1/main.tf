# Escenario 1 · AWS (Virginia + Oregon). Por defecto para AWS Academy Learner Lab.
module "plataforma" {
  source = "../modules/plataforma"
  providers = {
    aws.virginia = aws.virginia
    aws.oregon   = aws.oregon
    cloudflare   = cloudflare
  }

  domain_name            = var.domain_name
  aws_subdomain_prefix   = var.aws_subdomain_prefix
  vpn_host               = var.vpn_host
  environment            = var.environment
  db_password            = var.db_password
  db_instance_class      = var.db_instance_class
  headscale_image        = var.headscale_image
  aws_exit_instance_type = var.aws_exit_instance_type
  ssh_key_name           = var.ssh_key_name

  # El Learner Lab no deja crear roles. En cuenta propia: usar_labrole = false
  lab_role_name             = var.usar_labrole ? "LabRole" : null
  lab_instance_profile_name = var.usar_labrole ? "LabInstanceProfile" : null
}

data "aws_caller_identity" "current" {
  provider = aws.virginia
}
