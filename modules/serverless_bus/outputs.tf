output "lambda_function_name" {
  description = "Name of the starter health-check Lambda function."
  value       = aws_lambda_function.health.function_name
}

output "lambda_function_arn" {
  description = "ARN of the starter health-check Lambda function."
  value       = aws_lambda_function.health.arn
}

output "sqs_queue_arn" {
  description = "ARN of the main SQS events queue (SSE-SQS encrypted)."
  value       = aws_sqs_queue.events.arn
}

output "sqs_dlq_arn" {
  description = "ARN of the SQS dead-letter queue."
  value       = aws_sqs_queue.dlq.arn
}

output "sns_topic_arn" {
  description = "ARN of the SNS security alerts topic."
  value       = aws_sns_topic.alerts.arn
}

output "event_bus_name" {
  description = "Name of the custom EventBridge security bus."
  value       = aws_cloudwatch_event_bus.security.name
}

output "event_bus_arn" {
  description = "ARN of the custom EventBridge security bus."
  value       = aws_cloudwatch_event_bus.security.arn
}

output "state_machine_arn" {
  description = "ARN of the Step Functions Standard security workflow."
  value       = aws_sfn_state_machine.security_workflow.arn
}

output "cognito_user_pool_id" {
  description = "ID of the Cognito User Pool (ESSENTIALS tier)."
  value       = aws_cognito_user_pool.lab.id
}

output "dynamodb_table_name" {
  description = "Name of the Always Free provisioned DynamoDB table."
  value       = aws_dynamodb_table.lab_state.name
}

output "dynamodb_table_arn" {
  description = "ARN of the Always Free provisioned DynamoDB table."
  value       = aws_dynamodb_table.lab_state.arn
}

output "xray_sampling_rule_arn" {
  description = "ARN of the low-rate X-Ray sampling rule."
  value       = aws_xray_sampling_rule.lab_low_rate.arn
}
