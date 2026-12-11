# Réplica de Cognito en la región de recuperación: usuarios y contraseñas sobreviven a la caída
# de la principal. Necesita plan Essentials o Plus y una clave KMS multirregión.

terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      configuration_aliases = [aws, aws.dr]
    }
  }
}

variable "environment" {
  type = string
}

variable "user_pool_id" {
  type = string
}

variable "user_pool_modificado" {
  description = "Fecha del último cambio del pool: si Terraform lo toca, se vuelve a aplicar la configuración"
  type        = string
}

variable "client_id" {
  description = "Cliente OIDC de Headscale: necesita un estilo de managed login"
  type        = string
}

variable "dominio" {
  description = "Prefijo del dominio de inicio de sesión de Cognito"
  type        = string
}

data "aws_caller_identity" "current" {}
data "aws_region" "principal" {}
data "aws_region" "dr" {
  provider = aws.dr
}

locals {
  cuenta   = data.aws_caller_identity.current.account_id
  regiones = [data.aws_region.principal.name, data.aws_region.dr.name]
  pools    = [for r in local.regiones : "arn:aws:cognito-idp:${r}:${local.cuenta}:userpool/${var.user_pool_id}"]
  servicio = { Service = ["cognito-idp.amazonaws.com", "identitystore.amazonaws.com"] }

  politica = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "CognitoCifra"
        Effect    = "Allow"
        Principal = local.servicio
        Action    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKeyWithoutPlainText"]
        Resource  = "*"
        Condition = {
          ArnEquals    = { "aws:SourceArn" = local.pools }
          StringEquals = { "aws:SourceAccount" = local.cuenta }
          StringLike   = { "kms:EncryptionContext:aws:cognito-idp:userpool-arn" = local.pools }
        }
      },
      {
        Sid       = "CognitoDescribe"
        Effect    = "Allow"
        Principal = local.servicio
        Action    = "kms:DescribeKey"
        Resource  = "*"
        Condition = {
          ArnEquals    = { "aws:SourceArn" = local.pools }
          StringEquals = { "aws:SourceAccount" = local.cuenta }
        }
      },
      {
        Sid       = "UsuariosDeCognitoDescribe"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = "kms:DescribeKey"
        Resource  = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService"    = [for r in local.regiones : "cognito-idp.${r}.amazonaws.com"]
            "kms:CallerAccount" = local.cuenta
          }
        }
      },
      {
        Sid       = "UsuariosDeCognitoCifran"
        Effect    = "Allow"
        Principal = { AWS = "*" }
        Action    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncrypt*", "kms:GenerateDataKeyWithoutPlainText"]
        Resource  = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService"    = [for r in local.regiones : "cognito-idp.${r}.amazonaws.com"]
            "kms:CallerAccount" = local.cuenta
          }
          StringLike = { "kms:EncryptionContext:aws:cognito-idp:userpool-arn" = local.pools }
        }
      },
      {
        Sid       = "AdministrarLaClave"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${local.cuenta}:root" }
        Action    = "kms:*"
        Resource  = "*"
      }
    ]
  })
}

resource "aws_kms_key" "cognito" {
  description             = "Cifrado del user pool de Cognito (multirregión)"
  multi_region            = true
  deletion_window_in_days = 7
  policy                  = local.politica
}

resource "aws_kms_replica_key" "cognito" {
  provider                = aws.dr
  description             = "Réplica de la clave de Cognito"
  primary_key_arn         = aws_kms_key.cognito.arn
  deletion_window_in_days = 7
  policy                  = local.politica
}

# Vigila la API de Cognito en la región principal, que no conmuta: si deja de responder, el dominio
# de inicio de sesión pasa a la réplica
resource "aws_route53_health_check" "cognito" {
  type              = "HTTPS"
  fqdn              = "cognito-idp.${data.aws_region.principal.name}.amazonaws.com"
  port              = 443
  resource_path     = "/${var.user_pool_id}/.well-known/openid-configuration"
  enable_sni        = true
  failure_threshold = 3
  request_interval  = 30

  tags = {
    Name = "cognito-${var.environment}"
  }
}

locals {
  script = "${path.module}/../../scripts/cognito/replica.sh"
}

# Al destruir: se quita la réplica antes que las claves y el pool
resource "terraform_data" "retirar" {
  input = {
    script  = local.script
    pool    = var.user_pool_id
    region  = data.aws_region.principal.name
    replica = data.aws_region.dr.name
    dominio = var.dominio
  }

  provisioner "local-exec" {
    when    = destroy
    command = "bash '${self.input.script}' retirar ${self.input.pool} ${self.input.region} ${self.input.replica}"
  }

  depends_on = [aws_kms_replica_key.cognito, aws_route53_health_check.cognito]
}

resource "terraform_data" "aplicar" {
  triggers_replace = [var.user_pool_modificado, aws_kms_key.cognito.arn, aws_route53_health_check.cognito.id]

  provisioner "local-exec" {
    command = "bash '${local.script}' activar ${var.user_pool_id} ${data.aws_region.principal.name} ${data.aws_region.dr.name} ${aws_kms_key.cognito.arn} ${var.dominio} ${aws_route53_health_check.cognito.id} ${var.client_id}"
  }

  depends_on = [terraform_data.retirar]
}

# Emisor OIDC que sirve en las dos regiones. Depende de la réplica: Headscale se actualiza después
output "issuer_url" {
  value      = "https://issuer-cognito-idp.${data.aws_region.principal.name}.amazonaws.com/${var.user_pool_id}"
  depends_on = [terraform_data.aplicar]
}
