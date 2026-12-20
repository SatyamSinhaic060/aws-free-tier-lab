variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the lab VPC."
  type        = string
  default     = "10.10.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "enable_vpc_flow_logs" {
  description = "Enable VPC Flow Logs to a 7-day CloudWatch Log Group (counts toward CW ingestion Free Tier)."
  type        = bool
  default     = false
}

variable "cloudwatch_log_retention_days" {
  description = "Retention period in days for optional VPC Flow Logs (capped at 7 days)."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}

variable "enable_kms_cmk" {
  description = "Encrypt optional VPC Flow Logs group with the customer-managed KMS key when true."
  type        = bool
  default     = false
}

variable "kms_cmk_arn" {
  description = "Optional ARN of the customer-managed KMS key from core_security (null when disabled)."
  type        = string
  default     = null
}
