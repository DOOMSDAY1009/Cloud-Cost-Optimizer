output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "asg_name" {
  value = module.compute.asg_name
}

output "load_balancer_dns" {
  value = module.compute.alb_dns_name
}

output "reports_bucket" {
  value = module.storage.reports_bucket_name
}

output "api_endpoint" {
  description = "Base URL for the dashboard API"
  value       = module.api.api_endpoint
}

output "cloudwatch_dashboard_url" {
  value = module.monitoring.dashboard_url
}

output "sns_topic_arn" {
  value = module.monitoring.sns_topic_arn
}
