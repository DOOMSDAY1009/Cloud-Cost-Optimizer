resource "aws_apigatewayv2_api" "this" {
  name          = "${var.name_prefix}-api"
  protocol_type = "HTTP"
  description   = "Dashboard backend API"

  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "OPTIONS"]
    allow_headers = ["content-type", "authorization"]
    max_age       = 3600
  }
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = 100
    throttling_rate_limit  = 50
  }
}

# --- /metrics ---
resource "aws_apigatewayv2_integration" "metrics" {
  api_id                 = aws_apigatewayv2_api.this.id
  integration_type       = "AWS_PROXY"
  integration_uri        = var.metrics_lambda_invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "metrics" {
  api_id    = aws_apigatewayv2_api.this.id
  route_key = "GET /metrics"
  target    = "integrations/${aws_apigatewayv2_integration.metrics.id}"
}

resource "aws_lambda_permission" "metrics" {
  statement_id  = "AllowAPIGatewayInvokeMetrics"
  action        = "lambda:InvokeFunction"
  function_name = var.metrics_lambda_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*/*"
}

# --- /cost-analysis ---
resource "aws_apigatewayv2_integration" "cost" {
  api_id                 = aws_apigatewayv2_api.this.id
  integration_type       = "AWS_PROXY"
  integration_uri        = var.cost_lambda_invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "cost" {
  api_id    = aws_apigatewayv2_api.this.id
  route_key = "GET /cost-analysis"
  target    = "integrations/${aws_apigatewayv2_integration.cost.id}"
}

resource "aws_lambda_permission" "cost" {
  statement_id  = "AllowAPIGatewayInvokeCost"
  action        = "lambda:InvokeFunction"
  function_name = var.cost_lambda_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*/*"
}

# --- /recommendations ---
resource "aws_apigatewayv2_integration" "recommend" {
  api_id                 = aws_apigatewayv2_api.this.id
  integration_type       = "AWS_PROXY"
  integration_uri        = var.recommend_lambda_invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "recommend" {
  api_id    = aws_apigatewayv2_api.this.id
  route_key = "GET /recommendations"
  target    = "integrations/${aws_apigatewayv2_integration.recommend.id}"
}

resource "aws_lambda_permission" "recommend" {
  statement_id  = "AllowAPIGatewayInvokeRecommend"
  action        = "lambda:InvokeFunction"
  function_name = var.recommend_lambda_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*/*"
}
