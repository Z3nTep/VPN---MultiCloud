variable "domain_name" {
  description = "Dominio raíz en Cloudflare (ej. dominio.com)"
  type        = string
}

variable "aws_subdomain_prefix" {
  description = "Subdominio delegado de Cloudflare a Route 53 para AWS (ej. aws -> aws.dominio.com)"
  type        = string
  default     = "aws"
}

variable "cloudflare_api_token" {
  description = "Token API de Cloudflare con permisos de edición DNS"
  type        = string
  sensitive   = true
}

variable "environment" {
  description = "Entorno de despliegue (prod, staging)"
  type        = string
  default     = "prod"
}

variable "db_password" {
  description = "Opcional: contraseña de PostgreSQL. Sin definir, Terraform genera una"
  type        = string
  sensitive   = true
  default     = null
}

variable "budget_alert_email" {
  description = "Opcional: email para la alerta de AWS Budgets al 80%. Vacío = sin presupuesto"
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  description = "Límite mensual del presupuesto (AWS factura en USD)"
  type        = number
  default     = 100
}

variable "oci_node_count" {
  description = "Nodos de salida en OCI (0, 1 o 2)"
  type        = number
  default     = 2
}

variable "headscale_image" {
  description = "Imagen Docker de Headscale (-debug incluye /bin/sh para auto-generar y rotar la pre-auth key)"
  type        = string
  default     = "headscale/headscale:0.23.0-debug"
}

variable "aws_exit_instance_type" {
  description = "Tipo de instancia ARM para los ASG de salida en AWS (cambia aquí para escalar verticalmente)"
  type        = string
  default     = "t4g.nano"
}

variable "ssh_key_name" {
  description = "Opcional: nombre de Key Pair EC2 para acceso SSH de emergencia a los Gateways AWS"
  type        = string
  default     = ""
}

variable "oci_region" {
  description = "Región de Oracle Cloud (ej. eu-frankfurt-1, eu-madrid-1)"
  type        = string
  default     = "eu-frankfurt-1"
}

variable "oci_location_slug" {
  description = "Prefijo de nombre para los nodos en OCI (ej. eu-frankfurt)"
  type        = string
  default     = "eu-frankfurt"
}

variable "oci_tenancy_ocid" {
  description = "OCID del Tenancy de Oracle Cloud"
  type        = string
}

variable "oci_user_ocid" {
  description = "OCID del usuario de Oracle Cloud"
  type        = string
}

variable "oci_fingerprint" {
  description = "Fingerprint de la clave API de Oracle Cloud"
  type        = string
}

variable "oci_private_key_path" {
  description = "Ruta al fichero de clave privada PEM de Oracle Cloud"
  type        = string
}

variable "oci_compartment_id" {
  description = "OCID del compartimento de Oracle Cloud"
  type        = string
}

variable "oci_public_subnet_id" {
  description = "OCID de la subred pública en Oracle Cloud"
  type        = string
}

variable "oci_ad_name" {
  description = "Nombre del Availability Domain en Oracle Cloud"
  type        = string
}

variable "oci_shape" {
  description = "Máquina de los nodos de OCI: VM.Standard.E2.1.Micro (AMD) o VM.Standard.A1.Flex (ARM)"
  type        = string
  default     = "VM.Standard.E2.1.Micro"
}

variable "nat_por_az" {
  description = "true = un NAT Gateway por zona (alta disponibilidad); false = uno solo (más barato)"
  type        = bool
  default     = true
}

variable "db_aurora" {
  description = "true = Aurora Serverless v2 (escala sola); false = RDS PostgreSQL Multi-AZ"
  type        = bool
  default     = true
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
  description = "Copias a us-west-2 para recuperación ante desastres"
  type        = bool
  default     = true
}

variable "dr_retencion_dias" {
  description = "Días que se conservan las copias"
  type        = number
  default     = 2
}

variable "cognito_replica" {
  description = "Replicar los usuarios de Cognito en us-west-2"
  type        = bool
  default     = true
}
