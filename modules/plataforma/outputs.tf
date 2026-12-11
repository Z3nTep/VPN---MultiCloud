output "headscale_url" {
  value = "https://${local.vpn_fqdn}"
}

output "aws_subdomain" {
  value = local.aws_subdomain
}

output "route53_name_servers" {
  value = module.dns_delegation.route53_name_servers
}

output "nlb_dns_name" {
  value = module.control_plane.nlb_dns_name
}

output "acm_validation_options" {
  value = module.shared.acm_validation_options
}

output "cognito_user_pool_id" {
  value = module.shared.cognito_user_pool_id
}

output "cognito_client_id" {
  value = module.shared.cognito_client_id
}

output "cognito_client_secret" {
  value     = module.shared.cognito_client_secret
  sensitive = true
}

output "db_password" {
  value     = module.control_plane.db_password
  sensitive = true
}

output "audit_logs_bucket_id" {
  value = module.shared.audit_logs_bucket_id
}

output "audit_logs_bucket_arn" {
  value = module.shared.audit_logs_bucket_arn
}

output "ssm_authkey_param_name" {
  value = aws_ssm_parameter.authkey.name
}

output "ssm_authkey_param_arn" {
  value = aws_ssm_parameter.authkey.arn
}

output "virginia_asg_name" {
  value = module.exit_virginia.asg_name
}

output "oregon_asg_name" {
  value = module.exit_oregon.asg_name
}

output "dashboard_name" {
  value = module.observability.dashboard_name
}

output "cognito_issuer_url" {
  value = local.cognito_issuer_url
}
