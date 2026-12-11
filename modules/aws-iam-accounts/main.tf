data "aws_caller_identity" "current" {}

# ==============================================================================
# Simulación de cuentas Landing Zone (LL-1, LL-2, LP) mediante Grupos y Usuarios IAM
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. LL-1 · Shared & Identidad (ACM, Cognito, Route 53)
# ------------------------------------------------------------------------------
resource "aws_iam_group" "ll1_shared" {
  name = "z3nvpn-ll1-shared-${var.environment}"
}

resource "aws_iam_user" "ll1_admin" {
  name = "z3nvpn-admin-ll1-${var.environment}"
}

resource "aws_iam_user_group_membership" "ll1_admin" {
  user   = aws_iam_user.ll1_admin.name
  groups = [aws_iam_group.ll1_shared.name]
}

resource "aws_iam_policy" "ll1_shared" {
  name        = "z3nvpn-policy-ll1-shared-${var.environment}"
  description = "Permisos de cuenta Shared (LL-1): ACM, Cognito OIDC y Route 53"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ManageSharedIdentityAndCerts"
        Effect = "Allow"
        Action = [
          "acm:*",
          "cognito-idp:*",
          "route53:*"
        ]
        Resource = "*"
      },
      {
        Sid    = "DenyProdAndAuditMutations"
        Effect = "Deny"
        Action = [
          "rds:*",
          "ecs:*",
          "autoscaling:*",
          "s3:DeleteBucket",
          "s3:DeleteObject"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_group_policy_attachment" "ll1_shared" {
  group      = aws_iam_group.ll1_shared.name
  policy_arn = aws_iam_policy.ll1_shared.arn
}

# ------------------------------------------------------------------------------
# 2. LL-2 · Seguridad, Auditoría & Observabilidad (Logs S3, CloudWatch, Costes)
# ------------------------------------------------------------------------------
resource "aws_iam_group" "ll2_security" {
  name = "z3nvpn-ll2-security-${var.environment}"
}

resource "aws_iam_user" "ll2_auditor" {
  name = "z3nvpn-auditor-ll2-${var.environment}"
}

resource "aws_iam_user_group_membership" "ll2_auditor" {
  user   = aws_iam_user.ll2_auditor.name
  groups = [aws_iam_group.ll2_security.name]
}

resource "aws_iam_policy" "ll2_security" {
  name        = "z3nvpn-policy-ll2-security-${var.environment}"
  description = "Permisos de cuenta Seguridad/Auditoría (LL-2): lectura de logs S3, CloudWatch y Budgets"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadAuditLogsBucket"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:GetBucketLocation",
          "s3:GetBucketPolicy",
          "s3:GetLifecycleConfiguration"
        ]
        Resource = [
          var.audit_logs_bucket_arn,
          "${var.audit_logs_bucket_arn}/*"
        ]
      },
      {
        Sid    = "ObservabilityAndBilling"
        Effect = "Allow"
        Action = [
          "cloudwatch:*",
          "logs:Describe*",
          "logs:Get*",
          "logs:FilterLogEvents",
          "budgets:*",
          "ce:Get*",
          "ec2:Describe*",
          "ecs:Describe*",
          "ecs:List*",
          "rds:Describe*",
          "autoscaling:Describe*",
          "iam:Get*",
          "iam:List*"
        ]
        Resource = "*"
      },
      {
        Sid    = "ProtectAuditLogIntegrity"
        Effect = "Deny"
        Action = [
          "s3:DeleteObject",
          "s3:DeleteObjectVersion",
          "s3:DeleteBucket"
        ]
        Resource = [
          var.audit_logs_bucket_arn,
          "${var.audit_logs_bucket_arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_group_policy_attachment" "ll2_security" {
  group      = aws_iam_group.ll2_security.name
  policy_arn = aws_iam_policy.ll2_security.arn
}

# ------------------------------------------------------------------------------
# 3. LP · Producción (Control Plane ECS/RDS/NLB + Exit Nodes EC2/ASG)
# ------------------------------------------------------------------------------
resource "aws_iam_group" "lp_prod" {
  name = "z3nvpn-lp-prod-${var.environment}"
}

resource "aws_iam_user" "lp_ops" {
  name = "z3nvpn-ops-lp-${var.environment}"
}

resource "aws_iam_user_group_membership" "lp_ops" {
  user   = aws_iam_user.lp_ops.name
  groups = [aws_iam_group.lp_prod.name]
}

resource "aws_iam_policy" "lp_prod" {
  name        = "z3nvpn-policy-lp-prod-${var.environment}"
  description = "Permisos de cuenta Producción (LP): VPC, EC2/ASG, ECS, NLB, RDS, EFS"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ManageProductionInfra"
        Effect = "Allow"
        Action = [
          "ec2:*",
          "autoscaling:*",
          "ecs:*",
          "elasticloadbalancing:*",
          "rds:*",
          "elasticfilesystem:*",
          "logs:CreateLogGroup",
          "logs:PutRetentionPolicy",
          "logs:DescribeLogGroups"
        ]
        Resource = "*"
      },
      {
        Sid      = "PassRoleToECS"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/role-ecs-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "ecs-tasks.amazonaws.com"
          }
        }
      },
      {
        Sid      = "PassRoleToExitNodes"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/role-exit-ssm-*"
        Condition = {
          StringEquals = {
            "iam:PassedToService" = "ec2.amazonaws.com"
          }
        }
      },
      {
        Sid    = "ReadSharedResources"
        Effect = "Allow"
        Action = [
          "acm:DescribeCertificate",
          "acm:ListCertificates",
          "cognito-idp:Describe*"
        ]
        Resource = "*"
      },
      {
        Sid    = "DenyTamperingWithAuditLogsOrIAM"
        Effect = "Deny"
        Action = [
          "s3:DeleteBucket",
          "s3:DeleteObject",
          "s3:PutBucketPolicy",
          "s3:PutLifecycleConfiguration",
          "iam:CreateUser",
          "iam:DeleteUser",
          "iam:AttachGroupPolicy",
          "iam:PutGroupPolicy"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_group_policy_attachment" "lp_prod" {
  group      = aws_iam_group.lp_prod.name
  policy_arn = aws_iam_policy.lp_prod.arn
}

# Access Keys opcionales (desactivadas por defecto para no exponer secretos en tfstate)
resource "aws_iam_access_key" "ll1" {
  count = var.create_access_keys ? 1 : 0
  user  = aws_iam_user.ll1_admin.name
}

resource "aws_iam_access_key" "ll2" {
  count = var.create_access_keys ? 1 : 0
  user  = aws_iam_user.ll2_auditor.name
}

resource "aws_iam_access_key" "lp" {
  count = var.create_access_keys ? 1 : 0
  user  = aws_iam_user.lp_ops.name
}
