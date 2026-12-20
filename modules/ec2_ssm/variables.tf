variable "project_name" {
  description = "Short prefix used in resource names."
  type        = string
}

variable "environment" {
  description = "Environment label applied in instance tags."
  type        = string
}

variable "vpc_id" {
  description = "ID of the lab VPC from modules/networking."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs from modules/networking (used when enable_nat = false)."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Private subnet IDs from modules/networking (used when enable_nat = true)."
  type        = list(string)
}

variable "enable_nat" {
  description = "When false, places EC2 in public_subnet_ids[0] with a temporary Public IPv4 for SSM. When true, places EC2 in private_subnet_ids[0] with no Public IPv4."
  type        = bool
  default     = false
}

variable "existing_ssm_instance_profile_name" {
  description = "Existing IAM instance profile name for SSM Session Manager (matches semgrep-lab baseline)."
  type        = string
  default     = "Terraform"
}

variable "create_ssm_instance_profile" {
  description = "Set true only on a fresh AWS account that lacks the existing SSM instance profile."
  type        = bool
  default     = false
}

variable "ubuntu_ami_owner_id" {
  description = "Canonical official public AWS account ID for Ubuntu AMIs."
  type        = string
  default     = "099720109477"
}

variable "enable_kms_cmk" {
  description = "When true, encrypt the root EBS volume with the customer-managed KMS key (~$1/mo). Keep false to use free aws/ebs key."
  type        = bool
  default     = false
}

variable "kms_cmk_arn" {
  description = "Optional ARN of the customer-managed KMS key from core_security (null when disabled)."
  type        = string
  default     = null
}
