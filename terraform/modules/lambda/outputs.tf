output "metrics_lambda_invoke_arn" { value = aws_lambda_function.metrics.invoke_arn }
output "metrics_lambda_name"       { value = aws_lambda_function.metrics.function_name }

output "cost_lambda_invoke_arn" { value = aws_lambda_function.cost.invoke_arn }
output "cost_lambda_name"       { value = aws_lambda_function.cost.function_name }

output "recommend_lambda_invoke_arn" { value = aws_lambda_function.recommend.invoke_arn }
output "recommend_lambda_name"       { value = aws_lambda_function.recommend.function_name }

output "cost_optimizer_lambda_name" { value = aws_lambda_function.cost_optimizer.function_name }
output "predictive_lambda_name"     { value = aws_lambda_function.predictive.function_name }
