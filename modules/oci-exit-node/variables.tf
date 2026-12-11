variable "location_slug" {
  description = "Prefijo de ubicación para los nodos (ej. eu-frankfurt)"
  type        = string
  default     = "eu-frankfurt"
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

variable "environment" {
  description = "Entorno de despliegue"
  type        = string
}

variable "ssm_param_arn" {
  description = "ARN del parámetro SSM de la pre-auth key"
  type        = string
}

variable "oci_compartment_id" {
  description = "OCID del Compartment en OCI"
  type        = string
}

variable "oci_public_subnet_id" {
  description = "OCID de la subnet pública en OCI"
  type        = string
}

variable "oci_ad_name" {
  description = "Availability Domain de Frankfurt"
  type        = string
}

variable "shape" {
  description = "Forma de la instancia. E2.1.Micro (AMD, 1 GB) o A1.Flex (ARM Ampere); las dos son Always Free"
  type        = string
  default     = "VM.Standard.E2.1.Micro"
}

variable "node_count" {
  description = "Nodos de salida en OCI Frankfurt. Máximo 2 (límite Always Free)"
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 0 && var.node_count <= 2
    error_message = "node_count debe estar entre 0 y 2."
  }
}
