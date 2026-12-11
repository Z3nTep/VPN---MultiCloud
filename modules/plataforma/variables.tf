variable "domain_name" {
  type = string
}

variable "aws_subdomain_prefix" {
  type = string
}

variable "environment" {
  type = string
}

variable "db_instance_class" {
  type    = string
  default = "db.t4g.micro"
}

variable "db_password" {
  description = "null = generar una aleatoria"
  type        = string
  sensitive   = true
  default     = null
}

variable "headscale_image" {
  type = string
}

variable "aws_exit_instance_type" {
  type = string
}

variable "ssh_key_name" {
  type    = string
  default = ""
}

variable "lab_role_name" {
  description = "Learner Lab: LabRole. null = crear roles propios"
  type        = string
  default     = null
}

variable "lab_instance_profile_name" {
  description = "Learner Lab: LabInstanceProfile. null = crear instance profiles propios"
  type        = string
  default     = null
}

variable "budget_alert_email" {
  description = "Vacío = no crear presupuesto"
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  type    = number
  default = 100
}

variable "nat_por_az" {
  description = "true = un NAT Gateway por zona (alta disponibilidad); false = uno solo (más barato)"
  type        = bool
  default     = false
}

variable "db_aurora" {
  description = "true = Aurora Serverless v2 (escala sola); false = RDS PostgreSQL Multi-AZ"
  type        = bool
  default     = false
}

variable "db_aurora_version" {
  description = "Versión de Aurora PostgreSQL"
  type        = string
  default     = "16.13"
}

variable "db_acu_min" {
  description = "Potencia mínima de Aurora Serverless (ACU; 1 ACU = 2 GB de RAM)"
  type        = number
  default     = 0.5
}

variable "db_acu_max" {
  description = "Potencia máxima de Aurora Serverless (ACU); limita también el coste"
  type        = number
  default     = 4
}

variable "db_snapshot_identifier" {
  description = "ARN de una copia de la base anterior; solo se usa al crear Aurora"
  type        = string
  default     = null
}

variable "dr_activo" {
  description = "Copias a us-west-2 para recuperación ante desastres (requiere db_aurora)"
  type        = bool
  default     = false
}

variable "dr_retencion_dias" {
  description = "Días que se conservan las copias"
  type        = number
  default     = 2
}

variable "vpn_host" {
  description = "Nombre del servidor delante del subdominio. Vacío: el propio subdominio es la dirección (p. ej. vpn-1.dominio.com)"
  type        = string
  default     = "vpn"
}

variable "cognito_replica" {
  description = "Réplica de Cognito en us-west-2 (plan Essentials o Plus)"
  type        = bool
  default     = false
}
