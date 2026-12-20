# ==============================================================================
# Core Settings
# ==============================================================================

variable "aws_region" {
  description = "Primary AWS region for lab resources. Default matches semgrep-lab (ap-southeast-2). Switch to ap-south-1 (Mumbai) in terraform.tfvars if preferred."
  type        = string
  default     = "ap-southeast-2"
}

variable "project_name" {
  description = "Short prefix used in resource names and default tags."
  type        = string
  default     = "aws-free-tier-lab"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "project_name may only contain lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  description = "Environment label applied via provider default_tags."
  type        = string
  default     = "lab"
}

variable "vpc_cidr" {
  description = "CIDR block for the lab VPC."
  type        = string
  default     = "10.10.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block (e.g., 10.10.0.0/16)."
  }
}

variable "cloudwatch_log_retention_days" {
  description = "Retention period in days for CloudWatch Log Groups. Capped at 7 days per AGENTS.md cost guardrails."
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7], var.cloudwatch_log_retention_days)
    error_message = "cloudwatch_log_retention_days must be 1, 3, 5, or 7 to stay within Free Plan guardrails."
  }
}

# ==============================================================================
# Layer 1 — Always-Free Core Toggles (default: true, near $0/month)
# ==============================================================================

variable "enable_core_security" {
  description = "Enable Layer 1 core security module (IAM lab roles, CloudTrail mgmt trail, Budgets, CW logs, SSM Standard params, Resource Explorer)."
  type        = bool
  default     = true
}

variable "enable_networking" {
  description = "Enable Layer 1 networking module (VPC, public/private subnets, IGW, hardened default SG, free S3/DynamoDB Gateway Endpoints)."
  type        = bool
  default     = true
}

variable "enable_serverless_bus" {
  description = "Enable Layer 1 serverless module (Lambda, Step Functions Standard, EventBridge, SQS, SNS, Cognito, DynamoDB, X-Ray)."
  type        = bool
  default     = true
}

variable "enable_devops_edge" {
  description = "Enable Layer 1 DevOps & Edge module (ECR Public in us-east-1, CloudFront + OAC, CodeBuild, Glue Data Catalog)."
  type        = bool
  default     = true
}

# ==============================================================================
# Layer 1 Optional Cost / Setup Sub-Toggles (default: false)
# ==============================================================================

variable "enable_kms_cmk" {
  description = "Create a customer-managed KMS key (~$1/mo + API usage). Keep false to use free AWS-managed KMS keys."
  type        = bool
  default     = false
}

variable "enable_vpc_flow_logs" {
  description = "Enable VPC Flow Logs to CloudWatch (uses 7-day retention, counts toward CW ingestion allowance)."
  type        = bool
  default     = false
}

variable "enable_dynamodb_pitr" {
  description = "Enable DynamoDB Point-in-Time Recovery (billed per GB-month). Keep false for Always Free lab."
  type        = bool
  default     = false
}

variable "enable_codepipeline" {
  description = "Enable CodePipeline skeleton (configured as pipeline_type = V1 to stay in the 1 free active V1 pipeline/mo tier)."
  type        = bool
  default     = false
}

variable "enable_amplify" {
  description = "Enable optional AWS Amplify placeholder notes/resource (requires manual GitHub OAuth/token setup)."
  type        = bool
  default     = false
}

variable "enable_swf" {
  description = "Enable optional legacy Amazon SWF domain (prefer Step Functions for new workflows)."
  type        = bool
  default     = false
}

# Doc-only toggle: aws_simpledb_domain was removed in AWS provider v6.0
# tflint-ignore: terraform_unused_declarations
variable "enable_simpledb" {
  description = "Enable optional legacy Amazon SimpleDB note/placeholder (check modern provider support)."
  type        = bool
  default     = false
}

variable "enable_managed_prometheus" {
  description = "Enable optional Amazon Managed Service for Prometheus workspace (usage-based billing)."
  type        = bool
  default     = false
}

# ==============================================================================
# Core Security & Budgets Settings
# ==============================================================================

variable "budget_alert_email" {
  description = "Email address for AWS Budgets alert notifications. Leave empty (\"\") to skip creating email subscribers (safe for CI/CD)."
  type        = string
  default     = ""
}

variable "monthly_free_tier_tripwire_usd" {
  description = "First free AWS Budget: low-dollar tripwire alert (USD/month)."
  type        = number
  default     = 1
}

variable "monthly_credit_budget_usd" {
  description = "Second free AWS Budget: credit burn warning threshold (USD/month)."
  type        = number
  default     = 25
}

variable "cloudtrail_is_multi_region" {
  description = "Use a multi-region CloudTrail trail (management events only; still free for 1 trail and catches activity in other regions)."
  type        = bool
  default     = true
}

variable "cloudtrail_force_destroy" {
  description = "Allow Terraform destroy to delete the CloudTrail S3 bucket even when non-empty. Keep false for safety; set true only for intentional lab teardown."
  type        = bool
  default     = false
}

variable "edge_s3_force_destroy" {
  description = "Allow Terraform destroy to empty the CloudFront origin and optional CodePipeline artifact S3 buckets. Keep false for safety; set true only for lab teardown."
  type        = bool
  default     = false
}

# ==============================================================================
# Layer 2 — On-Demand Credit-Funded Labs (ALL default: false)
# ==============================================================================

variable "enable_ec2_ssm" {
  description = "Enable hardened Ubuntu 24.04 t3.micro EC2 lab accessed via SSM Session Manager (credits: EC2 + EBS + Public IPv4 when NAT is off)."
  type        = bool
  default     = false
}

variable "existing_ssm_instance_profile_name" {
  description = "Name of your existing IAM instance profile for SSM (matches semgrep-lab baseline)."
  type        = string
  default     = "Terraform"
}

variable "create_ssm_instance_profile" {
  description = "Set true only if deploying to a fresh AWS account that does not already have the existing SSM instance profile."
  type        = bool
  default     = false
}

variable "ubuntu_ami_owner_id" {
  description = "Public vendor AWS account ID for Canonical official Ubuntu AMIs (not your personal account ID)."
  type        = string
  default     = "099720109477"
}

variable "enable_eks" {
  description = "COST WARNING (~$73/mo control plane + nodes; requires enable_nat = true for private nodes): Enable hardened EKS lab cluster and minimal node group."
  type        = bool
  default     = false
}

variable "eks_kubernetes_version" {
  description = "EKS Kubernetes version in Standard Support (1.36 until Aug 2, 2027; 1.37 until Dec 1, 2027)."
  type        = string
  default     = "1.36"
}

variable "eks_node_instance_type" {
  description = "Instance type for the minimal EKS managed node group (t3.small supports 11 pods/node vs 4 on t3.micro)."
  type        = string
  default     = "t3.small"
}

variable "eks_endpoint_public_access" {
  description = "Expose EKS Kubernetes API publicly (default false). Restrict eks_endpoint_public_access_cidrs to your /32 IP if enabled."
  type        = bool
  default     = false
}

variable "eks_endpoint_public_access_cidrs" {
  description = "Approved IPv4 CIDRs allowed to reach the public EKS API endpoint (default empty — never use 0.0.0.0/0)."
  type        = list(string)
  default     = []
}

variable "enable_nat" {
  description = "COST WARNING (~$36+/mo incl. EIP): Enable single-AZ NAT Gateway in public subnet and route private subnets through it."
  type        = bool
  default     = false
}

variable "enable_alb" {
  description = "COST WARNING (~$18+/mo + LCU): Enable Application Load Balancer independently of NAT Gateway."
  type        = bool
  default     = false
}

variable "alb_allowed_cidrs" {
  description = "IPv4 CIDRs allowed to reach ALB port 80 (default empty = zero inbound exposure). Set your own /32 IP in terraform.tfvars when testing."
  type        = list(string)
  default     = []
}

variable "enable_data_ai_lab" {
  description = "Master toggle for Layer 2 data & AI lab module. Individual sub-flags below must also be set true to deploy paid resources."
  type        = bool
  default     = false
}

variable "enable_rds" {
  description = "COST WARNING (~$17-$20/mo): Enable RDS PostgreSQL db.t3.micro (20 GB gp3, private subnet only)."
  type        = bool
  default     = false
}

variable "rds_master_password" {
  description = "Write-only master password for RDS PostgreSQL (ephemeral; pass via TF_VAR_rds_master_password only when enable_rds = true)."
  type        = string
  sensitive   = true
  ephemeral   = true
  default     = null
}

variable "enable_elasticache" {
  description = "COST WARNING (~$17/mo): Enable ElastiCache cache.t3.micro (private subnet only)."
  type        = bool
  default     = false
}

variable "enable_api_gateway" {
  description = "Enable API Gateway HTTP API (usage-based; near $0 when idle)."
  type        = bool
  default     = false
}

variable "enable_route53_zone" {
  description = "COST WARNING ($0.50/mo fixed per zone): Enable Route 53 Hosted Zone."
  type        = bool
  default     = false
}

variable "route53_domain_name" {
  description = "Domain name for the optional Route 53 Hosted Zone (used only when enable_route53_zone = true)."
  type        = string
  default     = "lab.internal.example"
}

variable "enable_bedrock_iam" {
  description = "Enable least-privilege IAM policy for Amazon Bedrock foundation model invocation ($0 for policy; billed per token invoked)."
  type        = bool
  default     = false
}

variable "bedrock_allowed_model_arns" {
  description = "Explicit foundation-model or inference-profile ARNs allowed for Bedrock invocation (default uses single non-wildcard regional model ARN)."
  type        = list(string)
  default     = []
}
