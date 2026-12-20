output "vpc_id" {
  description = "ID of the lab VPC."
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "List of the two public subnet IDs across two AZs."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "List of the two isolated private subnet IDs across two AZs."
  value       = aws_subnet.private[*].id
}

output "public_route_table_id" {
  description = "ID of the public route table (routed to the Internet Gateway)."
  value       = aws_route_table.public.id
}

output "private_route_table_id" {
  description = "ID of the isolated private route table (with S3/DynamoDB Gateway Endpoints)."
  value       = aws_route_table.private.id
}

output "s3_gateway_endpoint_id" {
  description = "ID of the free S3 Gateway VPC Endpoint."
  value       = aws_vpc_endpoint.s3.id
}

output "dynamodb_gateway_endpoint_id" {
  description = "ID of the free DynamoDB Gateway VPC Endpoint."
  value       = aws_vpc_endpoint.dynamodb.id
}

output "flow_log_group_arn" {
  description = "ARN of the optional VPC Flow Logs CloudWatch Log Group (null when disabled)."
  value       = try(aws_cloudwatch_log_group.flow_logs[0].arn, null)
}
