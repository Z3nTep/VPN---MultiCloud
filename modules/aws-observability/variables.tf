variable "environment" {
  type = string
}

variable "target_group_arn_suffix" {
  type = string
}

variable "ecs_cluster_name" {
  type = string
}

variable "ecs_service_name" {
  type = string
}

variable "rds_instance_id" {
  type = string
}

variable "nlb_arn_suffix" {
  type = string
}

variable "virginia_asg_name" {
  type = string
}

variable "oregon_asg_name" {
  type = string
}

variable "monthly_budget_usd" {
  type    = number
  default = 100
}

variable "budget_alert_email" {
  description = "Opcional: email para alerta de AWS Budgets al 80%"
  type        = string
  default     = ""
}

variable "db_aurora" {
  type    = bool
  default = false
}
