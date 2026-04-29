output "sns_topic_arn" {
  value = aws_sns_topic.alerts.arn
}

output "app_log_group_name" {
  value = aws_cloudwatch_log_group.app.name
}

output "lambda_log_group_name" {
  value = aws_cloudwatch_log_group.lambda.name
}

output "dashboard_url" {
  value = "https://${data.aws_region.current.name}.console.aws.amazon.com/cloudwatch/home?region=${data.aws_region.current.name}#dashboards:name=${aws_cloudwatch_dashboard.main.dashboard_name}"
}
