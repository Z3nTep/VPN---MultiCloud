output "acm_cert_arn" {
  description = "ARN del certificado ACM validado en Route 53"
  value       = aws_acm_certificate_validation.vpn_cert.certificate_arn
}

output "acm_validation_options" {
  description = "Registros DNS requeridos para validar el certificado ACM"
  value       = aws_acm_certificate.vpn_cert.domain_validation_options
}

output "cognito_user_pool_id" {
  description = "ID del User Pool de AWS Cognito"
  value       = aws_cognito_user_pool.vpn_users.id
}

output "cognito_issuer_url" {
  description = "URL del emisor OIDC de Cognito"
  value       = "https://cognito-idp.${data.aws_region.current.name}.amazonaws.com/${aws_cognito_user_pool.vpn_users.id}"
}

output "cognito_client_id" {
  description = "Client ID de la aplicación OIDC en Cognito"
  value       = aws_cognito_user_pool_client.headscale_oidc.id
}

output "cognito_client_secret" {
  description = "Client Secret de la aplicación OIDC en Cognito"
  value       = aws_cognito_user_pool_client.headscale_oidc.client_secret
  sensitive   = true
}

output "audit_logs_bucket_id" {
  description = "Nombre del bucket S3 de auditoría y logs (depende de la política para NLB)"
  value       = aws_s3_bucket_policy.audit_logs.bucket
  # Quien escribe logs se destruye antes de vaciar el bucket
  depends_on = [terraform_data.vaciar_logs]
}

output "audit_logs_bucket_arn" {
  description = "ARN del bucket S3 de auditoría y logs"
  value       = aws_cloudformation_stack.audit_logs.outputs["Arn"]
  depends_on  = [terraform_data.vaciar_logs, aws_s3_bucket_policy.audit_logs]
}

output "cognito_domain" {
  description = "Prefijo del dominio de inicio de sesión"
  value       = aws_cognito_user_pool_domain.vpn_users.domain
}

output "cognito_user_pool_modificado" {
  value = aws_cognito_user_pool.vpn_users.last_modified_date
}
