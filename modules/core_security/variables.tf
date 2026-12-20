variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "environment" {
  description = "Environment label stored in SSM Parameter Store and tags."
  type        = string
}

variable "cloudwatch_log_retention_days" {
  description = "CloudWatch Log Group retention period in days (capped at 7 days)."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}

variable "cloudtrail_is_multi_region" {
  description = "Record management events from all AWS regions (still free for 1 trail)."
  type        = bool
  default     = true
}

variable "cloudtrail_force_destroy" {
  description = "Allow Terraform destroy to delete the CloudTrail S3 bucket even if it contains log files. Keep false for safety; set true only for intentional lab teardown."
  type        = bool
  default     = false
}

variable "enable_kms_cmk" {
  description = "Create an optional customer-managed KMS key (~$1/mo + API usage). Keep false to use free SSE-S3 / AWS-managed keys."
  type        = bool
  default     = false
}

variable "budget_alert_email" {
  description = "Email address for AWS Budgets alert notifications. Leave empty (\"\") to skip email subscribers."
  type        = string
  default     = ""
}

variable "monthly_free_tier_tripwire_usd" {
  description = "Monthly USD threshold for the first free AWS Budget (low-dollar tripwire alert)."
  type        = number
  default     = 1
}

variable "monthly_credit_budget_usd" {
  description = "Monthly USD threshold for the second free AWS Budget (credit burn warning)."
  type        = number
  default     = 25
}
