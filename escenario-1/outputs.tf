output "headscale_url" {
  description = "URL del Control Plane de Headscale"
  value       = module.plataforma.headscale_url
}

output "route53_delegated_nameservers" {
  value = module.plataforma.route53_name_servers
}

output "control_plane_nlb_dns_name" {
  value = module.plataforma.nlb_dns_name
}

output "cognito_user_pool_id" {
  value = module.plataforma.cognito_user_pool_id
}

output "audit_logs_bucket" {
  value = module.plataforma.audit_logs_bucket_id
}

output "virginia_asg_name" {
  value = module.plataforma.virginia_asg_name
}

output "oregon_asg_name" {
  value = module.plataforma.oregon_asg_name
}

output "cloudwatch_dashboard_name" {
  value = module.plataforma.dashboard_name
}

# Los usa scripts/migrar-desde-escenario-1.sh
output "environment" {
  value = var.environment
}

output "aws_subdomain_prefix" {
  value = var.aws_subdomain_prefix
}

output "usar_labrole" {
  value = var.usar_labrole
}

output "aws_account_id" {
  value = data.aws_caller_identity.current.account_id
}

# Secretos: no se muestran en "terraform output"; se consultan con "terraform output -raw <nombre>"
output "db_password" {
  value     = module.plataforma.db_password
  sensitive = true
}

output "cognito_client_secret" {
  value     = module.plataforma.cognito_client_secret
  sensitive = true
}

output "cloudflare_api_token" {
  value     = var.cloudflare_api_token
  sensitive = true
}
