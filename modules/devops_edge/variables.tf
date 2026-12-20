variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "cloudwatch_log_retention_days" {
  description = "Retention period in days for CodeBuild CloudWatch Log Group (capped at 7 days)."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}

variable "s3_force_destroy" {
  description = "Allow Terraform destroy to empty the static origin and optional pipeline artifact S3 buckets. Keep false for safety; set true only for lab teardown."
  type        = bool
  default     = false
}

variable "enable_kms_cmk" {
  description = "When true, encrypt S3/CodeBuild/CodePipeline with the customer-managed KMS key (~$1/mo). Keep false for Free Plan."
  type        = bool
  default     = false
}

variable "kms_cmk_arn" {
  description = "Optional ARN of the customer-managed KMS key from core_security (null when disabled)."
  type        = string
  default     = null
}

variable "enable_codepipeline" {
  description = "Enable CodePipeline V1 skeleton (1 free active V1 pipeline/mo; V2 bills per action execution minute)."
  type        = bool
  default     = false
}

variable "enable_amplify" {
  description = "Enable optional AWS Amplify app shell (requires manual GitHub OAuth/token setup)."
  type        = bool
  default     = false
}

variable "enable_swf" {
  description = "Enable optional legacy Amazon SWF domain (prefer Step Functions for new workflows)."
  type        = bool
  default     = false
}

variable "enable_managed_prometheus" {
  description = "Enable optional Amazon Managed Service for Prometheus workspace (usage-based; collectors cost ~$0.04/collector-hour)."
  type        = bool
  default     = false
}
