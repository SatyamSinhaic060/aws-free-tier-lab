# Root outputs — expanded as each module is added.

output "aws_region" {
  description = "Primary AWS region configured for this lab."
  value       = var.aws_region
}

output "enabled_feature_flags" {
  description = "Snapshot of Layer 1 and Layer 2 feature toggles for quick cost review before apply."
  value = {
    layer_1_always_free = {
      core_security  = var.enable_core_security
      networking     = var.enable_networking
      serverless_bus = var.enable_serverless_bus
      devops_edge    = var.enable_devops_edge
      codepipeline   = var.enable_codepipeline
    }
    layer_2_credit_funded = {
      ec2_ssm      = var.enable_ec2_ssm
      eks          = var.enable_eks
      nat          = var.enable_nat
      alb          = var.enable_alb
      data_ai_lab  = var.enable_data_ai_lab
      rds          = var.enable_rds
      elasticache  = var.enable_elasticache
      api_gateway  = var.enable_api_gateway
      route53_zone = var.enable_route53_zone
      bedrock_iam  = var.enable_bedrock_iam
    }
  }
}

output "core_security" {
  description = "Key outputs from the Layer 1 core_security module (null when disabled)."
  value = var.enable_core_security ? {
    cloudtrail_arn              = module.core_security[0].cloudtrail_arn
    cloudtrail_bucket_name      = module.core_security[0].cloudtrail_bucket_name
    cloudwatch_log_group_name   = module.core_security[0].cloudwatch_log_group_name
    security_auditor_role_arn   = module.core_security[0].security_auditor_role_arn
    lab_task_runner_role_arn    = module.core_security[0].lab_task_runner_role_arn
    resource_explorer_index_arn = module.core_security[0].resource_explorer_index_arn
    resource_explorer_view_arn  = module.core_security[0].resource_explorer_view_arn
    kms_cmk_arn                 = module.core_security[0].kms_cmk_arn
    shield_standard_note        = module.core_security[0].shield_standard_note
  } : null
}

output "networking" {
  description = "Key outputs from the Layer 1 networking module (null when disabled)."
  value = var.enable_networking ? {
    vpc_id                       = module.networking[0].vpc_id
    public_subnet_ids            = module.networking[0].public_subnet_ids
    private_subnet_ids           = module.networking[0].private_subnet_ids
    public_route_table_id        = module.networking[0].public_route_table_id
    private_route_table_id       = module.networking[0].private_route_table_id
    s3_gateway_endpoint_id       = module.networking[0].s3_gateway_endpoint_id
    dynamodb_gateway_endpoint_id = module.networking[0].dynamodb_gateway_endpoint_id
    flow_log_group_arn           = module.networking[0].flow_log_group_arn
  } : null
}

output "serverless_bus" {
  description = "Key outputs from the Layer 1 serverless_bus module (null when disabled)."
  value = var.enable_serverless_bus ? {
    lambda_function_name   = module.serverless_bus[0].lambda_function_name
    lambda_function_arn    = module.serverless_bus[0].lambda_function_arn
    sqs_queue_arn          = module.serverless_bus[0].sqs_queue_arn
    sqs_dlq_arn            = module.serverless_bus[0].sqs_dlq_arn
    sns_topic_arn          = module.serverless_bus[0].sns_topic_arn
    event_bus_name         = module.serverless_bus[0].event_bus_name
    state_machine_arn      = module.serverless_bus[0].state_machine_arn
    cognito_user_pool_id   = module.serverless_bus[0].cognito_user_pool_id
    dynamodb_table_name    = module.serverless_bus[0].dynamodb_table_name
    xray_sampling_rule_arn = module.serverless_bus[0].xray_sampling_rule_arn
  } : null
}

output "devops_edge" {
  description = "Key outputs from the Layer 1 devops_edge module (null when disabled)."
  value = var.enable_devops_edge ? {
    ecr_public_repository_uri  = module.devops_edge[0].ecr_public_repository_uri
    cloudfront_domain_name     = module.devops_edge[0].cloudfront_domain_name
    edge_origin_bucket_name    = module.devops_edge[0].edge_origin_bucket_name
    codebuild_project_name     = module.devops_edge[0].codebuild_project_name
    codepipeline_arn           = module.devops_edge[0].codepipeline_arn
    glue_catalog_database_name = module.devops_edge[0].glue_catalog_database_name
    amplify_app_id             = module.devops_edge[0].amplify_app_id
    swf_domain_arn             = module.devops_edge[0].swf_domain_arn
    prometheus_workspace_arn   = module.devops_edge[0].prometheus_workspace_arn
  } : null
}

output "ec2_ssm" {
  description = "Key outputs from the Layer 2 ec2_ssm module (null when disabled)."
  value = var.enable_ec2_ssm && var.enable_networking ? {
    instance_id         = module.ec2_ssm[0].instance_id
    security_group_id   = module.ec2_ssm[0].security_group_id
    subnet_placement    = module.ec2_ssm[0].subnet_placement
    ssm_connect_command = module.ec2_ssm[0].ssm_connect_command
  } : null
}

output "nat_alb" {
  description = "Key outputs from the Layer 2 nat_alb module (null when both flags are false)."
  value = (var.enable_nat || var.enable_alb) && var.enable_networking ? {
    nat_gateway_id        = module.nat_alb[0].nat_gateway_id
    nat_eip_public_ip     = module.nat_alb[0].nat_eip_public_ip
    nat_private_route_id  = module.nat_alb[0].nat_private_route_id
    alb_arn               = module.nat_alb[0].alb_arn
    alb_dns_name          = module.nat_alb[0].alb_dns_name
    alb_security_group_id = module.nat_alb[0].alb_security_group_id
    alb_target_group_arn  = module.nat_alb[0].alb_target_group_arn
  } : null
}

output "eks_lab" {
  description = "Key outputs from the Layer 2 eks_lab module (null when disabled)."
  value = var.enable_eks && var.enable_networking ? {
    cluster_name              = module.eks_lab[0].cluster_name
    cluster_arn               = module.eks_lab[0].cluster_arn
    cluster_endpoint          = module.eks_lab[0].cluster_endpoint
    cluster_version           = module.eks_lab[0].cluster_version
    cluster_security_group_id = module.eks_lab[0].cluster_security_group_id
    update_kubeconfig_command = module.eks_lab[0].update_kubeconfig_command
  } : null
}

output "data_ai_lab" {
  description = "Key outputs from the Layer 2 data_ai_lab module (null when disabled)."
  value = var.enable_data_ai_lab && var.enable_networking ? {
    rds_endpoint                 = module.data_ai_lab[0].rds_endpoint
    elasticache_primary_endpoint = module.data_ai_lab[0].elasticache_primary_endpoint
    api_gateway_endpoint         = module.data_ai_lab[0].api_gateway_endpoint
    route53_zone_id              = module.data_ai_lab[0].route53_zone_id
    bedrock_iam_policy_arn       = module.data_ai_lab[0].bedrock_iam_policy_arn
  } : null
}
