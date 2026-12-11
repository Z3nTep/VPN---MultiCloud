data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# 1. Certificado SSL Público para Headscale (0 €)
resource "aws_acm_certificate" "vpn_cert" {
  domain_name       = coalesce(var.vpn_fqdn, "vpn.${var.domain_name}")
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Validación DNS automática en la subzona de Route 53
resource "aws_route53_record" "cert_validation" {
  for_each = {
    for dvo in aws_acm_certificate.vpn_cert.domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      record = dvo.resource_record_value
      type   = dvo.resource_record_type
    }
  }

  allow_overwrite = true
  name            = each.value.name
  records         = [each.value.record]
  ttl             = 60
  type            = each.value.type
  zone_id         = var.route53_zone_id
}

resource "aws_acm_certificate_validation" "vpn_cert" {
  certificate_arn         = aws_acm_certificate.vpn_cert.arn
  validation_record_fqdns = [for record in aws_route53_record.cert_validation : record.fqdn]
}

# 2. AWS Cognito como proveedor OIDC para Headscale
resource "aws_cognito_user_pool" "vpn_users" {
  name                     = "capstone-vpn-users-${var.environment}"
  auto_verified_attributes = ["email"]

  # Sin autorregistro: las cuentas las crea el administrador (o, en el futuro, el backend de pagos)
  admin_create_user_config {
    allow_admin_create_user_only = true
  }
}

resource "aws_cognito_user_pool_domain" "vpn_users" {
  domain       = "z3nvpn-${var.environment}-${data.aws_caller_identity.current.account_id}"
  user_pool_id = aws_cognito_user_pool.vpn_users.id
  # 2 = managed login, necesario para que el inicio de sesión cambie de región
  managed_login_version = var.managed_login_version
}

resource "aws_cognito_user_pool_client" "headscale_oidc" {
  name                                 = "headscale-client"
  user_pool_id                         = aws_cognito_user_pool.vpn_users.id
  generate_secret                      = true
  allowed_oauth_flows_user_pool_client = true
  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "email", "profile"]
  supported_identity_providers         = ["COGNITO"]
  callback_urls                        = ["https://${coalesce(var.vpn_fqdn, "vpn.${var.domain_name}")}/oidc/callback"]
}

# 3. Bucket S3 con transición automática a S3 Glacier para logs y auditoría
# El bucket se crea con CloudFormation y no con aws_s3_bucket: el Learner Lab deniega
# s3:GetBucketObjectLockConfiguration (política de la organización), que ese recurso consulta siempre.
resource "aws_cloudformation_stack" "audit_logs" {
  name = "z3nvpn-audit-logs-${var.environment}"

  template_body = jsonencode({
    Resources = {
      Bucket = {
        Type       = "AWS::S3::Bucket"
        Properties = { BucketName = "z3nvpn-audit-logs-${var.environment}-${data.aws_caller_identity.current.account_id}" }
      }
    }
    Outputs = {
      Name = { Value = { Ref = "Bucket" } }
      Arn  = { Value = { "Fn::GetAtt" = ["Bucket", "Arn"] } }
    }
  })
}

# CloudFormation no borra un bucket con objetos: en el destroy se vacía antes (necesita el AWS CLI)
resource "terraform_data" "vaciar_logs" {
  input = aws_cloudformation_stack.audit_logs.outputs["Name"]

  provisioner "local-exec" {
    when    = destroy
    command = "aws s3 rm s3://${self.input} --recursive --only-show-errors"
  }
}

resource "aws_s3_bucket_public_access_block" "audit_logs" {
  bucket                  = aws_cloudformation_stack.audit_logs.outputs["Name"]
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "logs_to_glacier" {
  bucket = aws_cloudformation_stack.audit_logs.outputs["Name"]

  rule {
    id     = "archive-to-glacier"
    status = "Enabled"

    filter {} # todos los objetos

    transition {
      days          = 30
      storage_class = "GLACIER"
    }

    expiration {
      days = 365
    }
  }
}

# Política para permitir que VPC Flow Logs y NLB Access Logs escriban en el bucket
resource "aws_s3_bucket_policy" "audit_logs" {
  bucket = aws_cloudformation_stack.audit_logs.outputs["Name"]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AWSLogDeliveryWrite"
        Effect = "Allow"
        Principal = {
          Service = "delivery.logs.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_cloudformation_stack.audit_logs.outputs["Arn"]}/*"
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
            "s3:x-amz-acl"      = "bucket-owner-full-control"
          }
        }
      },
      {
        Sid    = "AWSLogDeliveryAclCheck"
        Effect = "Allow"
        Principal = {
          Service = "delivery.logs.amazonaws.com"
        }
        Action   = ["s3:GetBucketAcl", "s3:ListBucket"]
        Resource = aws_cloudformation_stack.audit_logs.outputs["Arn"]
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      }
    ]
  })
}
