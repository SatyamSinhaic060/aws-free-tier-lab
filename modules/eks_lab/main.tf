# ==============================================================================
# COST WARNING — LAYER 2 (CREDIT-FUNDED, OFF BY DEFAULT: enable_eks = false)
# ==============================================================================
# EKS is the MOST EXPENSIVE lab in this repository — NEVER leave it running!
#   - Control plane (Standard Support): ~$0.10/hr (~$73/mo)
#   - Control plane (Extended Support): ~$0.60/hr (+$0.50/hr surcharge!)
#     -> This module pins kubernetes_version = "1.36" and support_type = "STANDARD"
#   - Worker node (t3.small, 11 pods/node) + 20 GB gp3 EBS
#   - Private-subnet worker nodes REQUIRE `enable_nat = true` (+~$36-$47/mo)
#     while `enable_alb` can stay `false`!
# Toggle `enable_eks = false` (and `enable_nat = false` if unused) right after lab.
# ==============================================================================

data "aws_region" "current" {}

module "eks" {
  #checkov:skip=CKV_TF_1:Uses official Terraform Registry semver (~> 21.30) rather than a Git commit SHA for readable lab maintenance
  #checkov:skip=CKV_AWS_39:Public API access defaults to false; when toggled on, restrict eks_endpoint_public_access_cidrs to your /32 IP
  #checkov:skip=CKV_AWS_58:KMS CMK secrets encryption gated behind enable_kms_cmk = false to avoid ~$1/mo CMK cost
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  # v21 renamed arguments (no legacy cluster_* prefixes)
  name               = "${var.project_name}-eks"
  kubernetes_version = var.eks_kubernetes_version

  upgrade_policy = {
    support_type = "STANDARD"
  }

  vpc_id     = var.vpc_id
  subnet_ids = var.private_subnet_ids

  # Zero-trust API endpoint access & pure EKS Access Entries (no aws-auth ConfigMap)
  endpoint_private_access                  = true
  endpoint_public_access                   = var.eks_endpoint_public_access
  endpoint_public_access_cidrs             = var.eks_endpoint_public_access_cidrs
  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = true

  # KMS guardrail: v21 throws `encryption_config.0.provider.0.key_arn is required`
  # unless encryption_config is explicitly null when create_kms_key = false.
  create_kms_key = var.enable_kms_cmk
  encryption_config = var.enable_kms_cmk ? {
    resources = ["secrets"]
  } : null

  # Control plane logs: module defaults to 90 days — override strictly to 7 days!
  # Note: Control plane audit/api/authenticator logs ingest into CloudWatch Logs.
  enabled_log_types                      = ["audit", "api", "authenticator"]
  cloudwatch_log_group_retention_in_days = var.cloudwatch_log_retention_days

  # Core EKS addons (vpc-cni and eks-pod-identity-agent start before compute nodes)
  addons = {
    coredns = {}
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
  }

  # Minimal hardened managed node group (t3.small = 11 pods/node vs 4 on t3.micro)
  eks_managed_node_groups = {
    security_lab = {
      ami_type          = "AL2023_x86_64_STANDARD"
      instance_types    = [var.eks_node_instance_type]
      subnet_ids        = var.private_subnet_ids
      min_size          = 1
      desired_size      = 1
      max_size          = 2
      enable_monitoring = false

      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 1
      }

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = 20
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }
    }
  }
}
