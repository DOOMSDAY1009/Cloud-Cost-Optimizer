resource "aws_sns_topic" "alerts" {
  name = "${var.name_prefix}-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alert_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/aws/${var.name_prefix}/app"
  retention_in_days = 14
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/${var.name_prefix}/lambda"
  retention_in_days = 14
}

resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${var.name_prefix}-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", "${var.name_prefix}-asg"]
          ]
          period = 60
          stat   = "Average"
          region = data.aws_region.current.name
          title  = "ASG CPU Utilization"
          annotations = {
            horizontal = [
              { label = "Scale Out", value = var.scale_out_cpu_threshold, color = "#d62728" },
              { label = "Scale In", value = var.scale_in_cpu_threshold, color = "#2ca02c" }
            ]
          }
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["AWS/EC2", "NetworkIn", "AutoScalingGroupName", "${var.name_prefix}-asg"],
            [".", "NetworkOut", ".", "."]
          ]
          period = 60
          stat   = "Average"
          region = data.aws_region.current.name
          title  = "Network In/Out"
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["CWAgent", "mem_used_percent", "AutoScalingGroupName", "${var.name_prefix}-asg"]
          ]
          period = 60
          stat   = "Average"
          region = data.aws_region.current.name
          title  = "Memory Used %"
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6
        properties = {
          metrics = [
            ["AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", "${var.name_prefix}-asg"],
            [".", "GroupInServiceInstances", ".", "."]
          ]
          period = 60
          stat   = "Average"
          region = data.aws_region.current.name
          title  = "ASG Capacity"
        }
      }
    ]
  })
}

data "aws_region" "current" {}
