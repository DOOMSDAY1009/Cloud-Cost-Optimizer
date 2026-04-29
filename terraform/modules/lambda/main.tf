data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# --- Package each Lambda directory into a zip ---
data "archive_file" "cost_optimizer" {
  type        = "zip"
  source_dir  = "${path.root}/../lambda/cost_optimizer"
  output_path = "${path.module}/build/cost_optimizer.zip"
}

data "archive_file" "metrics" {
  type        = "zip"
  source_dir  = "${path.root}/../lambda/api_metrics"
  output_path = "${path.module}/build/api_metrics.zip"
}

data "archive_file" "cost" {
  type        = "zip"
  source_dir  = "${path.root}/../lambda/api_cost_analysis"
  output_path = "${path.module}/build/api_cost_analysis.zip"
}

data "archive_file" "recommend" {
  type        = "zip"
  source_dir  = "${path.root}/../lambda/api_recommendations"
  output_path = "${path.module}/build/api_recommendations.zip"
}

data "archive_file" "predictive" {
  type        = "zip"
  source_dir  = "${path.root}/../lambda/predictive_scaling"
  output_path = "${path.module}/build/predictive_scaling.zip"
}

# --- Shared IAM role for all Lambdas ---
resource "aws_iam_role" "lambda" {
  name = "${var.name_prefix}-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "logs" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_inline" {
  name = "${var.name_prefix}-lambda-inline"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:GetMetricData",
          "cloudwatch:ListMetrics",
          "ec2:DescribeInstances",
          "ec2:DescribeInstanceStatus",
          "ec2:StopInstances",
          "ec2:StartInstances",
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeScalingActivities",
          "autoscaling:SetDesiredCapacity",
          "autoscaling:UpdateAutoScalingGroup",
          "ce:GetCostAndUsage",
          "ce:GetCostForecast",
          "pricing:GetProducts"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          var.reports_bucket_arn,
          "${var.reports_bucket_arn}/*"
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = var.sns_topic_arn
      }
    ]
  })
}

locals {
  common_env = {
    REPORTS_BUCKET     = var.reports_bucket_name
    SNS_TOPIC_ARN      = var.sns_topic_arn
    ASG_NAME           = var.asg_name
    IDLE_CPU_THRESHOLD = tostring(var.idle_cpu_threshold)
    IDLE_HOURS         = tostring(var.idle_evaluation_hours)
    AUTO_STOP          = tostring(var.auto_stop_idle)
  }
}

# --- Cost Optimizer (scheduled) ---
resource "aws_lambda_function" "cost_optimizer" {
  function_name    = "${var.name_prefix}-cost-optimizer"
  role             = aws_iam_role.lambda.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 300
  memory_size      = 256
  filename         = data.archive_file.cost_optimizer.output_path
  source_code_hash = data.archive_file.cost_optimizer.output_base64sha256

  environment {
    variables = local.common_env
  }
}

resource "aws_cloudwatch_event_rule" "optimizer_schedule" {
  name                = "${var.name_prefix}-optimizer-schedule"
  description         = "Run cost optimizer every hour"
  schedule_expression = "rate(1 hour)"
}

resource "aws_cloudwatch_event_target" "optimizer_target" {
  rule      = aws_cloudwatch_event_rule.optimizer_schedule.name
  target_id = "cost-optimizer"
  arn       = aws_lambda_function.cost_optimizer.arn
}

resource "aws_lambda_permission" "optimizer_events" {
  statement_id  = "AllowExecutionFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.cost_optimizer.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.optimizer_schedule.arn
}

# --- API Lambdas ---
resource "aws_lambda_function" "metrics" {
  function_name    = "${var.name_prefix}-api-metrics"
  role             = aws_iam_role.lambda.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 30
  memory_size      = 256
  filename         = data.archive_file.metrics.output_path
  source_code_hash = data.archive_file.metrics.output_base64sha256

  environment { variables = local.common_env }
}

resource "aws_lambda_function" "cost" {
  function_name    = "${var.name_prefix}-api-cost-analysis"
  role             = aws_iam_role.lambda.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 30
  memory_size      = 256
  filename         = data.archive_file.cost.output_path
  source_code_hash = data.archive_file.cost.output_base64sha256

  environment { variables = local.common_env }
}

resource "aws_lambda_function" "recommend" {
  function_name    = "${var.name_prefix}-api-recommendations"
  role             = aws_iam_role.lambda.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 30
  memory_size      = 256
  filename         = data.archive_file.recommend.output_path
  source_code_hash = data.archive_file.recommend.output_base64sha256

  environment { variables = local.common_env }
}

# --- Predictive scaling (scheduled, every 15 min) ---
resource "aws_lambda_function" "predictive" {
  function_name    = "${var.name_prefix}-predictive-scaling"
  role             = aws_iam_role.lambda.arn
  handler          = "handler.lambda_handler"
  runtime          = "python3.11"
  timeout          = 120
  memory_size      = 256
  filename         = data.archive_file.predictive.output_path
  source_code_hash = data.archive_file.predictive.output_base64sha256

  environment { variables = local.common_env }
}

resource "aws_cloudwatch_event_rule" "predictive_schedule" {
  name                = "${var.name_prefix}-predictive-schedule"
  schedule_expression = "rate(15 minutes)"
}

resource "aws_cloudwatch_event_target" "predictive_target" {
  rule      = aws_cloudwatch_event_rule.predictive_schedule.name
  target_id = "predictive-scaling"
  arn       = aws_lambda_function.predictive.arn
}

resource "aws_lambda_permission" "predictive_events" {
  statement_id  = "AllowExecutionFromCloudWatch"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.predictive.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.predictive_schedule.arn
}
