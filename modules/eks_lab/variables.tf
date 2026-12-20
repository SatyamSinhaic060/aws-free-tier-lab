variable "project_name" {
  description = "Short prefix used for the EKS cluster and node group names."
  type        = string
}

variable "vpc_id" {
  description = "ID of the lab VPC from modules/networking."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs from modules/networking (worker nodes require enable_nat = true)."
  type        = list(string)
}

variable "eks_kubernetes_version" {
  description = "Kubernetes version in Standard Support (1.36 supported until Aug 2, 2027; 1.37 until Dec 1, 2027)."
  type        = string
  default     = "1.36"
}

variable "eks_node_instance_type" {
  description = "EC2 instance type for the minimal managed node group (t3.small supports 11 pods/node vs only 4 on t3.micro)."
  type        = string
  default     = "t3.small"
}

variable "eks_endpoint_public_access" {
  description = "Expose the Kubernetes API publicly (default false). If true, you MUST restrict eks_endpoint_public_access_cidrs to your /32 IP."
  type        = bool
  default     = false
}

variable "eks_endpoint_public_access_cidrs" {
  description = "Approved IPv4 CIDRs allowed to reach the public EKS API endpoint (default empty — never use 0.0.0.0/0)."
  type        = list(string)
  default     = []
}

variable "enable_kms_cmk" {
  description = "When true, creates an EKS secrets encryption KMS CMK (~$1/mo). When false, encryption_config is explicitly set to null."
  type        = bool
  default     = false
}

variable "cloudwatch_log_retention_days" {
  description = "CloudWatch Log Group retention for EKS control plane logs (capped at 7 days; module default is 90!)."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}
