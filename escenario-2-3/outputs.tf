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

output "gateway_oci_ips" {
  description = "IPs públicas de los Exit Nodes en Oracle Cloud"
  value       = module.exit_oci.oci_public_ips
}

output "cloudwatch_dashboard_name" {
  value = module.plataforma.dashboard_name
}

output "simulated_account_iam_groups" {
  value = module.iam_accounts.iam_groups
}

output "simulated_account_iam_users" {
  value = module.iam_accounts.iam_users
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

output "oci_ssm_reader_access_key_id" {
  value     = module.exit_oci.ssm_reader_access_key_id
  sensitive = true
}

output "oci_ssm_reader_secret_access_key" {
  value     = module.exit_oci.ssm_reader_secret_access_key
  sensitive = true
}

# Los usa escenario-dr para recuperar el servicio en otra región
output "aws_subdomain" {
  value = module.plataforma.aws_subdomain
}

output "cognito_client_id" {
  value = module.plataforma.cognito_client_id
}

output "cognito_issuer_url" {
  value = module.plataforma.cognito_issuer_url
}
