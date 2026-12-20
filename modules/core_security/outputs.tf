output "cloudtrail_arn" {
  description = "ARN of the multi-region management-events CloudTrail trail."
  value       = aws_cloudtrail.main.arn
}

output "cloudtrail_bucket_name" {
  description = "Name of the S3 bucket storing CloudTrail management logs (30-day expiry)."
  value       = aws_s3_bucket.cloudtrail_logs.bucket
}

output "cloudtrail_bucket_arn" {
  description = "ARN of the S3 bucket storing CloudTrail management logs."
  value       = aws_s3_bucket.cloudtrail_logs.arn
}

output "cloudwatch_log_group_name" {
  description = "Name of the core security CloudWatch Log Group (7-day retention)."
  value       = aws_cloudwatch_log_group.core_security.name
}

output "cloudwatch_log_group_arn" {
  description = "ARN of the core security CloudWatch Log Group."
  value       = aws_cloudwatch_log_group.core_security.arn
}

output "security_auditor_role_arn" {
  description = "ARN of the least-privilege read-only security auditor IAM role."
  value       = aws_iam_role.security_auditor.arn
}

output "lab_task_runner_role_arn" {
  description = "ARN of the minimal lab task runner IAM role."
  value       = aws_iam_role.lab_task_runner.arn
}

output "ssm_environment_parameter_arn" {
  description = "ARN of the Standard-tier SSM parameter holding the lab environment name."
  value       = aws_ssm_parameter.lab_environment.arn
}

output "ssm_security_baseline_parameter_arn" {
  description = "ARN of the Standard-tier SSM parameter summarizing baseline controls."
  value       = aws_ssm_parameter.lab_security_baseline.arn
}

output "resource_explorer_index_arn" {
  description = "ARN of the LOCAL Resource Explorer index."
  value       = aws_resourceexplorer2_index.local.arn
}

output "resource_explorer_view_arn" {
  description = "ARN of the default Resource Explorer view."
  value       = aws_resourceexplorer2_view.default.arn
}

output "kms_cmk_arn" {
  description = "ARN of the optional customer-managed KMS key (null when enable_kms_cmk = false)."
  value       = try(aws_kms_key.lab_cmk[0].arn, null)
}

output "shield_standard_note" {
  description = "Informational note about AWS Shield Standard."
  value       = "AWS Shield Standard is automatically active on this account at $0/month for L3/L4 DDoS protection."
}
