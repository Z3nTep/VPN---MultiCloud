output "dashboard_name" {
  description = "Nombre del Dashboard de CloudWatch"
  value       = aws_cloudwatch_dashboard.z3nvpn.dashboard_name
}
