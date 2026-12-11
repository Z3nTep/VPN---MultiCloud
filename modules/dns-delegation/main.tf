terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    cloudflare = {
      source = "cloudflare/cloudflare"
    }
  }
}

# Zona raíz existente en Cloudflare (ej. dominio.com)
data "cloudflare_zone" "root" {
  name = var.root_domain
}

# Subzona delegada en AWS Route 53 (ej. aws.dominio.com)
resource "aws_route53_zone" "aws_subzone" {
  name    = "${var.aws_subdomain_prefix}.${var.root_domain}"
  comment = "Subdominio delegado desde Cloudflare para infraestructura AWS Z3nVPN"
}

# 4 registros NS en Cloudflare apuntando a los servidores DNS de Route 53
resource "cloudflare_record" "aws_ns_delegation" {
  count   = 4
  zone_id = data.cloudflare_zone.root.id
  name    = var.aws_subdomain_prefix
  type    = "NS"
  content = aws_route53_zone.aws_subzone.name_servers[count.index]
  ttl     = 3600
}
