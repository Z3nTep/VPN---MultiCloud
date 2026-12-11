output "target_group_arn_suffix" {
  description = "Sufijo ARN del target group para métricas CloudWatch"
  value       = aws_lb_target_group.headscale_tg.arn_suffix
}

output "db_password" {
  description = "Contraseña de la base de datos en uso"
  value       = local.db_password
  sensitive   = true
}

output "nlb_dns_name" {
  description = "DNS público del NLB de Headscale"
  value       = aws_lb.headscale_nlb.dns_name
}

output "nlb_zone_id" {
  description = "Hosted Zone ID del NLB (para alias Route 53)"
  value       = aws_lb.headscale_nlb.zone_id
}

output "nlb_arn_suffix" {
  description = "Sufijo ARN del NLB para métricas CloudWatch"
  value       = aws_lb.headscale_nlb.arn_suffix
}

output "vpc_id" {
  description = "ID de la VPC del Control Plane"
  value       = aws_vpc.cp_vpc.id
}

output "ecs_cluster_name" {
  description = "Nombre del clúster ECS de Headscale"
  value       = aws_ecs_cluster.control_plane.name
}

output "ecs_service_name" {
  description = "Nombre del servicio ECS de Headscale"
  value       = aws_ecs_service.headscale.name
}

output "rds_instance_id" {
  description = "Identificador de la instancia RDS PostgreSQL"
  value       = var.db_aurora ? aws_rds_cluster.headscale[0].cluster_identifier : aws_db_instance.headscale[0].identifier
}

output "db_arn" {
  description = "ARN de la base de datos (lo usan las copias para DR)"
  value       = var.db_aurora ? aws_rds_cluster.headscale[0].arn : aws_db_instance.headscale[0].arn
}
