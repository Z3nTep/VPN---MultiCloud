output "route53_zone_id" {
  description = "ID de la Hosted Zone en Route 53 (espera a que los NS en Cloudflare existan)"
  value       = aws_route53_zone.aws_subzone.zone_id
  depends_on  = [cloudflare_record.aws_ns_delegation]
}

output "aws_subdomain" {
  description = "Subdominio completo gestionado en Route 53 (ej. aws.dominio.com)"
  value       = aws_route53_zone.aws_subzone.name
}

output "route53_name_servers" {
  description = "Servidores NS de Route 53 delegados en Cloudflare"
  value       = aws_route53_zone.aws_subzone.name_servers
}
