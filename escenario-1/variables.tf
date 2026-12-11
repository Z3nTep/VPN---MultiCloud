variable "domain_name" {
  description = "Dominio raíz en Cloudflare (ej. dominio.com)"
  type        = string
}

variable "aws_subdomain_prefix" {
  description = "Subdominio delegado a Route 53. Distinto del escenario 2-3 para que no choquen en Cloudflare"
  type        = string
  default     = "vpn-1"
}

variable "vpn_host" {
  description = "Vacío: la VPN queda en <prefijo>.<dominio> (vpn-1.dominio.com)"
  type        = string
  default     = ""
}

variable "cloudflare_api_token" {
  description = "Token API de Cloudflare con permisos de edición DNS"
  type        = string
  sensitive   = true
}

variable "environment" {
  description = "Entorno de despliegue"
  type        = string
  default     = "lab"
}

variable "usar_labrole" {
  description = "true en Learner Lab (usa LabRole/LabInstanceProfile); false en cuenta propia"
  type        = bool
  default     = true
}

variable "db_instance_class" {
  description = "Clase de la instancia RDS en el Learner Lab"
  type        = string
  default     = "db.t3.micro"
}

variable "db_password" {
  description = "Opcional: contraseña de PostgreSQL. Sin definir, Terraform genera una"
  type        = string
  sensitive   = true
  default     = null
}

variable "headscale_image" {
  description = "Imagen Docker de Headscale (-debug incluye /bin/sh para generar y rotar la pre-auth key)"
  type        = string
  default     = "headscale/headscale:0.23.0-debug"
}

variable "aws_exit_instance_type" {
  description = "Tipo de instancia ARM para los ASG de salida en AWS"
  type        = string
  default     = "t4g.nano"
}

variable "ssh_key_name" {
  description = "Opcional: Key Pair EC2 para SSH de emergencia a los gateways (abre el puerto 22)"
  type        = string
  default     = ""
}
