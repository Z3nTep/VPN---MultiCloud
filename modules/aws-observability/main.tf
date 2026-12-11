data "aws_region" "current" {}

# Dashboard unificado en CloudWatch (Control Plane + Data Plane Virginia/Oregon + Coste)
resource "aws_cloudwatch_dashboard" "z3nvpn" {
  dashboard_name = "Z3nVPN-${var.environment}"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 8
        height = 6
        properties = {
          title  = "Control Plane · Headscale ECS (CPU / RAM)"
          region = data.aws_region.current.name
          stat   = "Average"
          period = 60
          metrics = [
            ["AWS/ECS", "CPUUtilization", "ClusterName", var.ecs_cluster_name, "ServiceName", var.ecs_service_name],
            [".", "MemoryUtilization", ".", ".", ".", "."]
          ]
        }
      },
      {
        type   = "metric"
        x      = 8
        y      = 0
        width  = 8
        height = 6
        properties = {
          title  = var.db_aurora ? "Control Plane · Aurora Serverless v2 (ACU y conexiones)" : "Control Plane · RDS PostgreSQL Multi-AZ"
          region = data.aws_region.current.name
          stat   = "Average"
          period = 60
          metrics = jsondecode(var.db_aurora ? jsonencode([
            ["AWS/RDS", "ServerlessDatabaseCapacity", "DBClusterIdentifier", var.rds_instance_id],
            [".", "ACUUtilization", ".", ".", { yAxis = "right" }],
            [".", "DatabaseConnections", ".", ".", { yAxis = "right" }]
            ]) : jsonencode([
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", var.rds_instance_id],
            [".", "DatabaseConnections", ".", "."]
          ]))
        }
      },
      {
        type   = "metric"
        x      = 16
        y      = 0
        width  = 8
        height = 6
        properties = {
          title  = "Control Plane · NLB Flujos Activos y Targets Sanos"
          region = data.aws_region.current.name
          stat   = "Average"
          period = 60
          metrics = [
            ["AWS/NetworkELB", "ActiveFlowCount", "LoadBalancer", var.nlb_arn_suffix],
            [".", "HealthyHostCount", "TargetGroup", var.target_group_arn_suffix, "LoadBalancer", var.nlb_arn_suffix]
          ]
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "Exit Node Virginia (us-east-1) · ASG CPU y Red"
          region = "us-east-1"
          stat   = "Average"
          period = 60
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", var.virginia_asg_name],
            [".", "NetworkIn", ".", ".", { yAxis = "right" }],
            [".", "NetworkOut", ".", ".", { yAxis = "right" }]
          ]
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6
        properties = {
          title  = "Exit Node Oregon (us-west-2) · ASG CPU y Red"
          region = "us-west-2"
          stat   = "Average"
          period = 60
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", var.oregon_asg_name],
            [".", "NetworkIn", ".", ".", { yAxis = "right" }],
            [".", "NetworkOut", ".", ".", { yAxis = "right" }]
          ]
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 24
        height = 5
        properties = {
          title  = "Coste Estimado Acumulado AWS (USD) - Requiere Billing Alerts habilitado"
          region = "us-east-1"
          stat   = "Maximum"
          period = 21600
          metrics = [
            ["AWS/Billing", "EstimatedCharges", "Currency", "USD"]
          ]
        }
      }
    ]
  })
}

# Presupuesto mensual con alerta al 80% del gasto real
resource "aws_budgets_budget" "monthly" {
  count        = var.budget_alert_email != "" ? 1 : 0
  name         = "z3nvpn-monthly-budget-${var.environment}"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}
