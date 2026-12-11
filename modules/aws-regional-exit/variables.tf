variable "environment" {
  description = "Entorno de despliegue (evita choques de nombres IAM)"
  type        = string
}

variable "ssm_param_arn" {
  description = "ARN del parámetro SSM de la pre-auth key"
  type        = string
}

variable "instance_profile_name" {
  description = "Instance profile preexistente (Learner Lab: LabInstanceProfile). null = crear uno"
  type        = string
  default     = null
}

variable "location_slug" {
  description = "Identificador de la ubicación (ej. us-virginia, us-oregon)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR de la VPC regional"
  type        = string
}

variable "domain_name" {
  description = "Dominio principal donde escucha Headscale"
  type        = string
}

variable "ssm_param_name" {
  description = "Nombre del parámetro SSM donde ECS Headscale publica la pre-auth key"
  type        = string
}

variable "ssm_region" {
  description = "Región AWS donde reside el parámetro SSM"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "Tipo de instancia ARM para el Exit Node"
  type        = string
  default     = "t4g.nano"
}

variable "desired_capacity" {
  description = "Número de instancias en el ASG (1 por defecto; si >1 usa sufijo único por nodo)"
  type        = number
  default     = 1
}

variable "ssh_key_name" {
  description = "Opcional: Key Pair EC2 para SSH"
  type        = string
  default     = ""
}

variable "audit_logs_bucket_arn" {
  description = "ARN del bucket S3 para VPC Flow Logs"
  type        = string
}

variable "servidor_url" {
  description = "Dirección de Headscale si no es https://vpn.<domain_name>"
  type        = string
  default     = null
}
