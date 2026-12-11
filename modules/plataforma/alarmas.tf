# Alarmas de CloudWatch con aviso por correo. Solo se crean si hay un correo de alertas.
# Una alarma solo puede avisar a un tema SNS de su misma región: hay uno en Virginia y otro en Oregon.
# AWS envía a cada suscripción un correo que hay que confirmar.
# Los nodos de OCI no se vigilan: no publican métricas en CloudWatch.

locals {
  alarmas = var.budget_alert_email != "" ? 1 : 0
}

resource "aws_sns_topic" "alertas_virginia" {
  count    = local.alarmas
  provider = aws.virginia
  name     = "z3nvpn-alertas-${var.environment}"
}

resource "aws_sns_topic_subscription" "alertas_virginia" {
  count     = local.alarmas
  provider  = aws.virginia
  topic_arn = aws_sns_topic.alertas_virginia[0].arn
  protocol  = "email"
  endpoint  = var.budget_alert_email
}

resource "aws_sns_topic" "alertas_oregon" {
  count    = local.alarmas
  provider = aws.oregon
  name     = "z3nvpn-alertas-${var.environment}"
}

resource "aws_sns_topic_subscription" "alertas_oregon" {
  count     = local.alarmas
  provider  = aws.oregon
  topic_arn = aws_sns_topic.alertas_oregon[0].arn
  protocol  = "email"
  endpoint  = var.budget_alert_email
}

resource "aws_cloudwatch_metric_alarm" "headscale_caido" {
  count               = local.alarmas
  provider            = aws.virginia
  alarm_name          = "z3nvpn-headscale-sin-destino-sano-${var.environment}"
  alarm_description   = "El NLB no tiene ninguna tarea de Headscale sana: no hay altas ni inicios de sesión"
  namespace           = "AWS/NetworkELB"
  metric_name         = "HealthyHostCount"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.alertas_virginia[0].arn]
  ok_actions          = [aws_sns_topic.alertas_virginia[0].arn]

  dimensions = {
    LoadBalancer = module.control_plane.nlb_arn_suffix
    TargetGroup  = module.control_plane.target_group_arn_suffix
  }
}

# Con Aurora avisa cuando se acerca a db_acu_max (ya no puede crecer más); con RDS, por CPU
resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  count               = local.alarmas
  provider            = aws.virginia
  alarm_name          = var.db_aurora ? "z3nvpn-db-cerca-del-maximo-${var.environment}" : "z3nvpn-rds-cpu-${var.environment}"
  alarm_description   = var.db_aurora ? "Aurora lleva 15 minutos por encima del 80 % de su potencia máxima" : "CPU de la base de datos por encima del 80 % durante 15 minutos"
  namespace           = "AWS/RDS"
  metric_name         = var.db_aurora ? "ACUUtilization" : "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alertas_virginia[0].arn]

  dimensions = var.db_aurora ? {
    DBClusterIdentifier = module.control_plane.rds_instance_id
    } : {
    DBInstanceIdentifier = module.control_plane.rds_instance_id
  }
}

resource "aws_cloudwatch_metric_alarm" "salida_virginia" {
  count               = local.alarmas
  provider            = aws.virginia
  alarm_name          = "z3nvpn-sin-nodo-virginia-${var.environment}"
  alarm_description   = "El Auto Scaling de Virginia no tiene ninguna instancia en servicio"
  namespace           = "AWS/AutoScaling"
  metric_name         = "GroupInServiceInstances"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.alertas_virginia[0].arn]
  ok_actions          = [aws_sns_topic.alertas_virginia[0].arn]

  dimensions = {
    AutoScalingGroupName = module.exit_virginia.asg_name
  }
}

resource "aws_cloudwatch_metric_alarm" "salida_oregon" {
  count               = local.alarmas
  provider            = aws.oregon
  alarm_name          = "z3nvpn-sin-nodo-oregon-${var.environment}"
  alarm_description   = "El Auto Scaling de Oregon no tiene ninguna instancia en servicio"
  namespace           = "AWS/AutoScaling"
  metric_name         = "GroupInServiceInstances"
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = [aws_sns_topic.alertas_oregon[0].arn]
  ok_actions          = [aws_sns_topic.alertas_oregon[0].arn]

  dimensions = {
    AutoScalingGroupName = module.exit_oregon.asg_name
  }
}
