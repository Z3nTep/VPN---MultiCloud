output "ssm_reader_access_key_id" {
  value     = aws_iam_access_key.ssm_reader.id
  sensitive = true
}

output "ssm_reader_secret_access_key" {
  value     = aws_iam_access_key.ssm_reader.secret
  sensitive = true
}

output "oci_public_ips" {
  description = "IPs públicas asignadas a los Exit Nodes en OCI"
  value       = oci_core_instance.oci_exit_node[*].public_ip
}
