output "rds_endpoint" {
  description = "Connection endpoint for the optional RDS PostgreSQL instance (null when disabled)."
  value       = try(aws_db_instance.postgres[0].endpoint, null)
}

output "elasticache_primary_endpoint" {
  description = "Primary TLS endpoint for the optional ElastiCache Valkey cluster (null when disabled)."
  value       = try(aws_elasticache_replication_group.valkey[0].primary_endpoint_address, null)
}

output "api_gateway_endpoint" {
  description = "Base URL of the optional API Gateway HTTP API (null when disabled)."
  value       = try(aws_apigatewayv2_api.http[0].api_endpoint, null)
}

output "route53_zone_id" {
  description = "Hosted Zone ID of the optional Route 53 zone (null when disabled)."
  value       = try(aws_route53_zone.lab[0].zone_id, null)
}

output "bedrock_iam_policy_arn" {
  description = "ARN of the least-privilege Amazon Bedrock invocation policy (null when disabled)."
  value       = try(aws_iam_policy.bedrock_invoke[0].arn, null)
}
