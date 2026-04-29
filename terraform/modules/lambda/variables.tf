variable "name_prefix" { type = string }
variable "reports_bucket_name" { type = string }
variable "reports_bucket_arn" { type = string }
variable "sns_topic_arn" { type = string }
variable "asg_name" { type = string }
variable "idle_cpu_threshold" { type = number }
variable "idle_evaluation_hours" { type = number }
variable "auto_stop_idle" { type = bool }
