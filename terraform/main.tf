data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name_prefix = "${var.project_name}-${var.environment}"
  azs         = slice(data.aws_availability_zones.available.names, 0, length(var.public_subnet_cidrs))
}

module "vpc" {
  source = "./modules/vpc"

  name_prefix          = local.name_prefix
  vpc_cidr             = var.vpc_cidr
  azs                  = local.azs
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}

module "storage" {
  source = "./modules/storage"

  name_prefix = local.name_prefix
}

module "monitoring" {
  source = "./modules/monitoring"

  name_prefix             = local.name_prefix
  alert_email             = var.alert_email
  scale_out_cpu_threshold = var.scale_out_cpu_threshold
  scale_in_cpu_threshold  = var.scale_in_cpu_threshold
}

module "compute" {
  source = "./modules/compute"

  name_prefix             = local.name_prefix
  vpc_id                  = module.vpc.vpc_id
  public_subnet_ids       = module.vpc.public_subnet_ids
  instance_type           = var.instance_type
  ssh_key_name            = var.ssh_key_name
  asg_min_size            = var.asg_min_size
  asg_max_size            = var.asg_max_size
  asg_desired_capacity    = var.asg_desired_capacity
  scale_out_cpu_threshold = var.scale_out_cpu_threshold
  scale_in_cpu_threshold  = var.scale_in_cpu_threshold
  reports_bucket_name     = module.storage.reports_bucket_name
  sns_topic_arn           = module.monitoring.sns_topic_arn
}

module "lambda" {
  source = "./modules/lambda"

  name_prefix           = local.name_prefix
  reports_bucket_name   = module.storage.reports_bucket_name
  reports_bucket_arn    = module.storage.reports_bucket_arn
  sns_topic_arn         = module.monitoring.sns_topic_arn
  asg_name              = module.compute.asg_name
  idle_cpu_threshold    = var.idle_cpu_threshold
  idle_evaluation_hours = var.idle_evaluation_hours
  auto_stop_idle        = var.auto_stop_idle
}

module "api" {
  source = "./modules/api"

  name_prefix                  = local.name_prefix
  metrics_lambda_invoke_arn    = module.lambda.metrics_lambda_invoke_arn
  metrics_lambda_name          = module.lambda.metrics_lambda_name
  cost_lambda_invoke_arn       = module.lambda.cost_lambda_invoke_arn
  cost_lambda_name             = module.lambda.cost_lambda_name
  recommend_lambda_invoke_arn  = module.lambda.recommend_lambda_invoke_arn
  recommend_lambda_name        = module.lambda.recommend_lambda_name
}
