variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "vpc_id" {
  description = "ID of the lab VPC from modules/networking."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block used to scope private database/cache ingress rules."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs from modules/networking for RDS and ElastiCache."
  type        = list(string)
}

variable "cloudwatch_log_retention_days" {
  description = "CloudWatch Log Group retention for API Gateway access logs (capped at 7 days)."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}

variable "enable_kms_cmk" {
  description = "When true, encrypts RDS/ElastiCache/logs with the optional customer-managed KMS key (~$1/mo). Keep false for Free Plan."
  type        = bool
  default     = false
}

variable "kms_cmk_arn" {
  description = "Optional ARN of the customer-managed KMS key from core_security (null when disabled)."
  type        = string
  default     = null
}

# --- Independent Layer 2 Sub-Flags (ALL default: false) ---

variable "enable_rds" {
  description = "COST WARNING (~$17-$20/mo): Enable RDS PostgreSQL db.t3.micro (20 GB gp3, private subnet only)."
  type        = bool
  default     = false
}

variable "rds_master_username" {
  description = "Master username for the optional RDS PostgreSQL instance (not a secret)."
  type        = string
  default     = "labadmin"
}

variable "rds_master_password" {
  description = "Write-only master password for RDS PostgreSQL (ephemeral; never stored in Terraform state). Set via TF_VAR_rds_master_password only when enable_rds = true."
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
}

variable "rds_password_wo_version" {
  description = "Increment to rotate the write-only RDS master password."
  type        = number
  default     = 1
}

variable "enable_elasticache" {
  description = "COST WARNING (~$17/mo): Enable ElastiCache Valkey 8.1 cache.t3.micro (private subnet, encrypted)."
  type        = bool
  default     = false
}

variable "enable_api_gateway" {
  description = "Enable API Gateway HTTP API (usage-based; near $0 when idle)."
  type        = bool
  default     = false
}

variable "enable_route53_zone" {
  description = "COST WARNING ($0.50/mo fixed if kept > 12 hours): Enable Route 53 Hosted Zone."
  type        = bool
  default     = false
}

variable "route53_domain_name" {
  description = "Domain name for the optional Route 53 Hosted Zone."
  type        = string
  default     = "lab.internal.example"
}

variable "route53_is_private" {
  description = "Keep true for a VPC-private hosted zone (safer for internal labs). Set false only if you own a public domain."
  type        = bool
  default     = true
}

variable "enable_bedrock_iam" {
  description = "Enable least-privilege IAM policy for Amazon Bedrock ($0 policy; billed per token invoked)."
  type        = bool
  default     = false
}

variable "bedrock_allowed_model_arns" {
  description = "Explicit foundation-model or inference-profile ARNs allowed for Bedrock invocation (never use '*')."
  type        = list(string)
  default     = []
}
