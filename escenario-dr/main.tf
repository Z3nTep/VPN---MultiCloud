# Recuperación ante desastres: levanta el control plane en us-west-2 a partir de la última copia.
# No se despliega a diario: solo cuando falla us-east-1 (o en un simulacro). Ver docs/DR.md
terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = "us-west-2"
}

variable "punto_recuperacion" {
  description = "ARN de la copia de la base de datos en us-west-2 (lo busca scripts/dr/recuperar.sh)"
  type        = string
}

variable "headscale_image" {
  type    = string
  default = "headscale/headscale:0.23.0-debug"
}

# Datos del despliegue principal (su estado está en este ordenador, no en la región caída)
data "terraform_remote_state" "principal" {
  backend = "local"
  config  = { path = "${path.module}/../escenario-2-3/terraform.tfstate" }
}

data "aws_caller_identity" "current" {}

locals {
  principal = data.terraform_remote_state.principal.outputs
  dominio   = local.principal.aws_subdomain # aws.<dominio>: la misma dirección que usan los clientes
}

# Certificado en esta región. El registro DNS que lo valida ya lo creó el despliegue principal
# (es el mismo para el mismo dominio y cuenta), así que no se crea ni se borra aquí
resource "aws_acm_certificate" "vpn" {
  domain_name       = "vpn.${local.dominio}"
  validation_method = "DNS"
}

resource "aws_acm_certificate_validation" "vpn" {
  certificate_arn = aws_acm_certificate.vpn.arn
}

resource "aws_ssm_parameter" "authkey" {
  name      = "/z3nvpn/dr/headscale_authkey"
  type      = "SecureString"
  value     = "pendiente"
  overwrite = true

  lifecycle {
    ignore_changes = [value]
  }
}

module "control_plane" {
  source = "../modules/aws-control-plane"

  environment     = "dr"
  domain_name     = local.dominio
  acm_cert_arn    = aws_acm_certificate_validation.vpn.certificate_arn
  headscale_image = var.headscale_image
  # Con la réplica de Cognito es el emisor multirregión, que sigue respondiendo sin us-east-1
  cognito_issuer_url     = try(local.principal.cognito_issuer_url, "https://cognito-idp.us-east-1.amazonaws.com/${local.principal.cognito_user_pool_id}")
  cognito_client_id      = local.principal.cognito_client_id
  cognito_client_secret  = local.principal.cognito_client_secret
  db_password            = local.principal.db_password
  db_aurora              = true
  db_snapshot_identifier = var.punto_recuperacion
  nat_por_az             = false # recuperación: lo mínimo para volver a funcionar
  registros_s3           = false
  ssm_authkey_param_name = aws_ssm_parameter.authkey.name
  ssm_authkey_param_arn  = aws_ssm_parameter.authkey.arn
  clave_noise_origen_arn = "arn:aws:ssm:us-west-2:${data.aws_caller_identity.current.account_id}:parameter/z3nvpn/prod/noise_private_key"
}

output "nlb_dns_name" {
  value = module.control_plane.nlb_dns_name
}

output "nlb_zone_id" {
  value = module.control_plane.nlb_zone_id
}

output "dominio" {
  value = local.dominio
}
