variable "environment" {
  description = "Entorno de despliegue"
  type        = string
}

variable "audit_logs_bucket_arn" {
  description = "ARN del bucket S3 de auditoría (protegido contra borrado)"
  type        = string
}

variable "create_access_keys" {
  description = "Si es true, crea Access Keys para los usuarios IAM (se guardan en tfstate)"
  type        = bool
  default     = false
}
