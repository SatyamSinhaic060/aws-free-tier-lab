# ==============================================================================
# Layer 1 — Always-Free Core Modules (default: true, near $0/month)
# ==============================================================================

module "core_security" {
  source = "./modules/core_security"
  count  = var.enable_core_security ? 1 : 0

  project_name                   = var.project_name
  environment                    = var.environment
  cloudwatch_log_retention_days  = var.cloudwatch_log_retention_days
  cloudtrail_is_multi_region     = var.cloudtrail_is_multi_region
  cloudtrail_force_destroy       = var.cloudtrail_force_destroy
  enable_kms_cmk                 = var.enable_kms_cmk
  budget_alert_email             = var.budget_alert_email
  monthly_free_tier_tripwire_usd = var.monthly_free_tier_tripwire_usd
  monthly_credit_budget_usd      = var.monthly_credit_budget_usd
}

module "networking" {
  source = "./modules/networking"
  count  = var.enable_networking ? 1 : 0

  project_name                  = var.project_name
  vpc_cidr                      = var.vpc_cidr
  enable_vpc_flow_logs          = var.enable_vpc_flow_logs
  cloudwatch_log_retention_days = var.cloudwatch_log_retention_days
  enable_kms_cmk                = var.enable_kms_cmk
  kms_cmk_arn                   = try(module.core_security[0].kms_cmk_arn, null)
}

module "serverless_bus" {
  source = "./modules/serverless_bus"
  count  = var.enable_serverless_bus ? 1 : 0

  project_name                  = var.project_name
  environment                   = var.environment
  cloudwatch_log_retention_days = var.cloudwatch_log_retention_days
  enable_kms_cmk                = var.enable_kms_cmk
  kms_cmk_arn                   = try(module.core_security[0].kms_cmk_arn, null)
  enable_dynamodb_pitr          = var.enable_dynamodb_pitr
}

module "devops_edge" {
  source = "./modules/devops_edge"
  count  = var.enable_devops_edge ? 1 : 0

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  project_name                  = var.project_name
  cloudwatch_log_retention_days = var.cloudwatch_log_retention_days
  s3_force_destroy              = var.edge_s3_force_destroy
  enable_kms_cmk                = var.enable_kms_cmk
  kms_cmk_arn                   = try(module.core_security[0].kms_cmk_arn, null)
  enable_codepipeline           = var.enable_codepipeline
  enable_amplify                = var.enable_amplify
  enable_swf                    = var.enable_swf
  enable_managed_prometheus     = var.enable_managed_prometheus
}

# ==============================================================================
# Layer 2 — On-Demand Credit-Funded Labs (ALL default: false)
# ==============================================================================

module "nat_alb" {
  source = "./modules/nat_alb"
  count  = (var.enable_nat || var.enable_alb) && var.enable_networking ? 1 : 0

  project_name           = var.project_name
  vpc_id                 = module.networking[0].vpc_id
  vpc_cidr               = var.vpc_cidr
  public_subnet_ids      = module.networking[0].public_subnet_ids
  private_route_table_id = module.networking[0].private_route_table_id
  enable_nat             = var.enable_nat
  enable_alb             = var.enable_alb
  alb_allowed_cidrs      = var.alb_allowed_cidrs
}

module "ec2_ssm" {
  source = "./modules/ec2_ssm"
  count  = var.enable_ec2_ssm && var.enable_networking ? 1 : 0

  project_name                       = var.project_name
  environment                        = var.environment
  vpc_id                             = module.networking[0].vpc_id
  public_subnet_ids                  = module.networking[0].public_subnet_ids
  private_subnet_ids                 = module.networking[0].private_subnet_ids
  enable_nat                         = var.enable_nat
  existing_ssm_instance_profile_name = var.existing_ssm_instance_profile_name
  create_ssm_instance_profile        = var.create_ssm_instance_profile
  ubuntu_ami_owner_id                = var.ubuntu_ami_owner_id
  enable_kms_cmk                     = var.enable_kms_cmk
  kms_cmk_arn                        = try(module.core_security[0].kms_cmk_arn, null)

  # Wait for NAT Gateway route when both enable_nat = true and enable_ec2_ssm = true
  # so private-subnet EC2 can reach SSM immediately on boot.
  depends_on = [module.nat_alb]
}

module "eks_lab" {
  source = "./modules/eks_lab"
  count  = var.enable_eks && var.enable_networking ? 1 : 0

  project_name                     = var.project_name
  vpc_id                           = module.networking[0].vpc_id
  private_subnet_ids               = module.networking[0].private_subnet_ids
  eks_kubernetes_version           = var.eks_kubernetes_version
  eks_node_instance_type           = var.eks_node_instance_type
  eks_endpoint_public_access       = var.eks_endpoint_public_access
  eks_endpoint_public_access_cidrs = var.eks_endpoint_public_access_cidrs
  enable_kms_cmk                   = var.enable_kms_cmk
  cloudwatch_log_retention_days    = var.cloudwatch_log_retention_days

  # Wait for NAT Gateway route so private-subnet worker nodes can bootstrap cleanly.
  depends_on = [module.nat_alb]
}

module "data_ai_lab" {
  source = "./modules/data_ai_lab"
  count  = var.enable_data_ai_lab && var.enable_networking ? 1 : 0

  project_name                  = var.project_name
  vpc_id                        = module.networking[0].vpc_id
  vpc_cidr                      = var.vpc_cidr
  private_subnet_ids            = module.networking[0].private_subnet_ids
  cloudwatch_log_retention_days = var.cloudwatch_log_retention_days
  enable_kms_cmk                = var.enable_kms_cmk
  kms_cmk_arn                   = try(module.core_security[0].kms_cmk_arn, null)
  enable_rds                    = var.enable_rds
  rds_master_password           = var.rds_master_password
  enable_elasticache            = var.enable_elasticache
  enable_api_gateway            = var.enable_api_gateway
  enable_route53_zone           = var.enable_route53_zone
  route53_domain_name           = var.route53_domain_name
  enable_bedrock_iam            = var.enable_bedrock_iam
  bedrock_allowed_model_arns    = var.bedrock_allowed_model_arns
}
