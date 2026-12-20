variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "environment" {
  description = "Environment label passed to the health-check Lambda (non-secret)."
  type        = string
}

variable "cloudwatch_log_retention_days" {
  description = "Retention period in days for Lambda and Step Functions CloudWatch Log Groups (max 7)."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}

variable "enable_kms_cmk" {
  description = "When true, encrypt SNS/logs with the customer-managed KMS key (~$1/mo). Keep false for Free Plan."
  type        = bool
  default     = false
}

variable "kms_cmk_arn" {
  description = "Optional ARN of the customer-managed KMS key from core_security (null when disabled)."
  type        = string
  default     = null
}

variable "enable_dynamodb_pitr" {
  description = "Enable DynamoDB Point-in-Time Recovery (billed per GB-month). Keep false for Always Free lab."
  type        = bool
  default     = false
}
