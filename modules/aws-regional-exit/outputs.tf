output "asg_name" {
  description = "Nombre del Auto Scaling Group del Exit Node"
  value       = aws_autoscaling_group.gateway_asg.name
}

output "launch_template_id" {
  description = "ID del Launch Template del Exit Node"
  value       = aws_launch_template.gateway.id
}

output "vpc_id" {
  description = "ID de la VPC regional"
  value       = aws_vpc.exit_vpc.id
}
