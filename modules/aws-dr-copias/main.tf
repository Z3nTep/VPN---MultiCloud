# DR (copia y restauración): copia la base de datos cada hora y la duplica en otra región.
terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      configuration_aliases = [aws.dr]
    }
  }
}

variable "environment" {
  type = string
}

variable "db_arn" {
  description = "ARN del clúster Aurora que se copia"
  type        = string
}

variable "retencion_dias" {
  type    = number
  default = 2
}

resource "aws_backup_vault" "origen" {
  name          = "z3nvpn-copias-${var.environment}"
  force_destroy = true # demo: permite destroy limpio
}

resource "aws_backup_vault" "dr" {
  provider      = aws.dr
  name          = "z3nvpn-copias-${var.environment}"
  force_destroy = true
}

resource "aws_iam_role" "copias" {
  name = "role-z3nvpn-copias-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "copias" {
  for_each = toset([
    "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup",
    "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
  ])
  role       = aws_iam_role.copias.name
  policy_arn = each.value
}

resource "aws_backup_plan" "base_de_datos" {
  name = "z3nvpn-copias-${var.environment}"

  rule {
    rule_name         = "cada-hora"
    target_vault_name = aws_backup_vault.origen.name
    schedule          = "cron(0 * * * ? *)"
    start_window      = 60
    completion_window = 180

    lifecycle {
      delete_after = var.retencion_dias
    }

    copy_action {
      destination_vault_arn = aws_backup_vault.dr.arn

      lifecycle {
        delete_after = var.retencion_dias
      }
    }
  }
}

resource "aws_backup_selection" "base_de_datos" {
  name         = "base-de-datos"
  plan_id      = aws_backup_plan.base_de_datos.id
  iam_role_arn = aws_iam_role.copias.arn
  resources    = [var.db_arn]

  depends_on = [aws_iam_role_policy_attachment.copias]
}

output "boveda_dr" {
  value = aws_backup_vault.dr.name
}
