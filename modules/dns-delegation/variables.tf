variable "root_domain" {
  description = "Dominio raíz alojado en Cloudflare (ej. dominio.com)"
  type        = string
}

variable "aws_subdomain_prefix" {
  description = "Prefijo del subdominio delegado a Route 53 (ej. aws)"
  type        = string
  default     = "aws"
}
