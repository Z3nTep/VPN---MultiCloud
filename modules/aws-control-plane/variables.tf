variable "domain_name" {
  description = "Dominio principal del servicio VPN"
  type        = string
}

variable "environment" {
  description = "Entorno de despliegue"
  type        = string
}

variable "acm_cert_arn" {
  description = "ARN del certificado ACM para vpn.<domain_name>"
  type        = string
}

variable "cognito_issuer_url" {
  description = "Issuer URL de Cognito OIDC"
  type        = string
}

variable "cognito_client_id" {
  description = "Client ID de Cognito OIDC"
  type        = string
}

variable "cognito_client_secret" {
  description = "Client Secret de Cognito OIDC"
  type        = string
  sensitive   = true
}

variable "db_instance_class" {
  description = "Clase de la instancia RDS"
  type        = string
  default     = "db.t4g.micro"
}

variable "db_password" {
  description = "Contraseña maestra de RDS PostgreSQL. null = generar una aleatoria"
  type        = string
  sensitive   = true
  default     = null
}

variable "lab_role_name" {
  description = "Rol IAM preexistente (Learner Lab: LabRole). null = crear roles propios"
  type        = string
  default     = null
}

variable "ssm_authkey_param_name" {
  description = "Nombre del parámetro SSM donde se publica la pre-auth key"
  type        = string
}

variable "ssm_authkey_param_arn" {
  description = "ARN del parámetro SSM de la pre-auth key"
  type        = string
}

variable "headscale_image" {
  description = "Imagen Docker de Headscale"
  type        = string
}

variable "audit_logs_bucket_id" {
  description = "Nombre del bucket S3 de logs"
  type        = string
  default     = null
}

variable "audit_logs_bucket_arn" {
  description = "ARN del bucket S3 de logs"
  type        = string
  default     = null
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

variable "registros_s3" {
  description = "Guardar en S3 los logs del NLB y los Flow Logs (el bucket debe estar en la misma región)"
  type        = bool
  default     = true
}

variable "clave_noise_copia_region" {
  description = "DR: región donde copiar la clave de identidad de Headscale. null = no copiar"
  type        = string
  default     = null
}

variable "clave_noise_copia_nombre" {
  description = "DR: parámetro SSM de esa región"
  type        = string
  default     = null
}

variable "clave_noise_copia_arn" {
  description = "DR: ARN de ese parámetro"
  type        = string
  default     = null
}

variable "clave_noise_origen_arn" {
  description = "Recuperación: parámetro SSM del que tomar la clave de identidad. null = generar una nueva"
  type        = string
  default     = null
}

variable "vpn_fqdn" {
  description = "Dirección de la VPN. Sin definir: vpn.<domain_name>"
  type        = string
  default     = null
}
