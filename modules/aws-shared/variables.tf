variable "domain_name" {
  description = "Dominio principal del servicio VPN"
  type        = string
}

variable "environment" {
  description = "Entorno de despliegue (prod, staging)"
  type        = string
}

variable "route53_zone_id" {
  description = "Opcional: Hosted Zone ID en Route 53 para validación DNS automática de ACM"
  type        = string
  default     = ""
}

variable "vpn_fqdn" {
  description = "Dirección de la VPN. Sin definir: vpn.<domain_name>"
  type        = string
  default     = null
}

variable "managed_login_version" {
  description = "1 = página clásica; 2 = managed login (lo exige la réplica de Cognito)"
  type        = number
  default     = 1
}
