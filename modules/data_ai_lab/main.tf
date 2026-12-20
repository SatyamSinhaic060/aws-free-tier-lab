# ==============================================================================
# COST WARNING — LAYER 2 (CREDIT-FUNDED, ALL SUB-FLAGS DEFAULT: false)
# ==============================================================================
# Every paid resource in this module has its own independent boolean flag so
# you can spin up a single lab without paying for the others:
#   - RDS PostgreSQL db.t3.micro + 20 GB gp3: ~$17-$20/mo running
#   - ElastiCache Valkey 8.1 cache.t3.micro: ~$17/mo running
#   - API Gateway HTTP API: usage-based (~$0 when idle; ~$1.00/M req)
#   - Route 53 Hosted Zone: $0.50/mo fixed per zone if kept > 12 hours
#   - Bedrock IAM Policy: $0/mo (billed per input/output token when invoked)
# Toggle sub-flags back to `false` immediately after each lab!
# ==============================================================================

data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  rds_identifier    = substr("${var.project_name}-pg", 0, 63)
  valkey_id         = substr("${var.project_name}-valkey", 0, 40)
  route53_zone_name = var.route53_domain_name != "" ? var.route53_domain_name : "lab.internal.example"

  # Non-wildcard default ARN per CIS AWS Foundations v7.1.0 Control 7.1.1 (never "Resource": "*").
  bedrock_model_arns = length(var.bedrock_allowed_model_arns) > 0 ? var.bedrock_allowed_model_arns : [
    "arn:${data.aws_partition.current.partition}:bedrock:${data.aws_region.current.region}::foundation-model/amazon.nova-micro-v1:0",
  ]
}

# ==============================================================================
# 1. RDS PostgreSQL 17 (Standard Support through 2030; write-only password_wo)
# ==============================================================================

resource "aws_db_subnet_group" "postgres" {
  count       = var.enable_rds ? 1 : 0
  name        = "${var.project_name}-pg-subnets"
  description = "Private subnets only for the optional RDS PostgreSQL lab instance."
  subnet_ids  = var.private_subnet_ids
}

resource "aws_security_group" "postgres" {
  count       = var.enable_rds ? 1 : 0
  name        = "${var.project_name}-rds-pg-sg"
  description = "PostgreSQL 5432 inbound from lab VPC CIDR only (no 0.0.0.0/0)."
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "postgres_vpc_only" {
  count             = var.enable_rds ? 1 : 0
  security_group_id = aws_security_group.postgres[0].id
  description       = "Allow PostgreSQL TCP 5432 strictly from inside the lab VPC"
  cidr_ipv4         = var.vpc_cidr
  from_port         = 5432
  to_port           = 5432
  ip_protocol       = "tcp"
}

resource "aws_db_instance" "postgres" {
  #checkov:skip=CKV_AWS_157:Single-AZ intentionally used to halve RDS cost in Free Plan lab
  #checkov:skip=CKV_AWS_161:IAM DB authentication IS enabled; check note for PostgreSQL password_wo bootstrap
  #checkov:skip=CKV_AWS_129:CloudWatch log exports omitted by default to stay inside 5 GB CW Free Tier
  #checkov:skip=CKV_AWS_118:Enhanced Monitoring disabled to avoid extra CloudWatch cost
  #checkov:skip=CKV_AWS_293:Deletion protection disabled so lab teardown works cleanly
  #checkov:skip=CKV2_AWS_30:Query logging disabled to avoid extra CloudWatch ingestion costs
  #checkov:skip=CKV2_AWS_69:SSL enforcement handled via RDS parameter group default in PG 17 (rds.force_ssl=1)
  count                               = var.enable_rds ? 1 : 0
  identifier                          = local.rds_identifier
  engine                              = "postgres"
  engine_version                      = "17" # Standard Support through 2030 (never PG 13 Extended Support!)
  instance_class                      = "db.t3.micro"
  allocated_storage                   = 20
  storage_type                        = "gp3"
  storage_encrypted                   = true
  kms_key_id                          = var.enable_kms_cmk ? var.kms_cmk_arn : null
  multi_az                            = false
  publicly_accessible                 = false
  db_subnet_group_name                = aws_db_subnet_group.postgres[0].name
  vpc_security_group_ids              = [aws_security_group.postgres[0].id]
  username                            = var.rds_master_username
  iam_database_authentication_enabled = true

  # Terraform 1.11+ write-only password: NOT persisted in Terraform state AND avoids
  # the $0.40/secret/mo Secrets Manager charge. Pass via TF_VAR_rds_master_password.
  # Paid alternative: remove password_wo* and set `manage_master_user_password = true`.
  password_wo         = var.rds_master_password
  password_wo_version = var.rds_password_wo_version

  backup_retention_period         = 1
  enabled_cloudwatch_logs_exports = []
  auto_minor_version_upgrade      = true
  copy_tags_to_snapshot           = true
  skip_final_snapshot             = true
  deletion_protection             = false
}

# ==============================================================================
# 2. ElastiCache Valkey 8.1 (avoid Redis OSS 4/5 Extended Support surcharges)
# ==============================================================================

resource "aws_elasticache_subnet_group" "valkey" {
  count       = var.enable_elasticache ? 1 : 0
  name        = "${var.project_name}-valkey-subnets"
  description = "Private subnets only for the optional ElastiCache Valkey lab cluster."
  subnet_ids  = var.private_subnet_ids
}

resource "aws_security_group" "valkey" {
  count       = var.enable_elasticache ? 1 : 0
  name        = "${var.project_name}-valkey-sg"
  description = "Valkey 6379 inbound from lab VPC CIDR only (no 0.0.0.0/0)."
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "valkey_vpc_only" {
  count             = var.enable_elasticache ? 1 : 0
  security_group_id = aws_security_group.valkey[0].id
  description       = "Allow Valkey TLS TCP 6379 strictly from inside the lab VPC"
  cidr_ipv4         = var.vpc_cidr
  from_port         = 6379
  to_port           = 6379
  ip_protocol       = "tcp"
}

resource "aws_elasticache_replication_group" "valkey" {
  #checkov:skip=CKV_AWS_191:Uses free AWS-managed encryption at rest unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_226:Single-node cluster keeps cost minimal; set automatic_failover_enabled = true in production multi-AZ
  #checkov:skip=CKV2_AWS_50:Multi-AZ automatic failover requires 2+ nodes (doubling cost); intentionally single-node for Free Plan lab
  count                      = var.enable_elasticache ? 1 : 0
  replication_group_id       = local.valkey_id
  description                = "Valkey 8.1 encrypted cache for security lab"
  engine                     = "valkey"
  engine_version             = "8.1"
  node_type                  = "cache.t3.micro"
  num_cache_clusters         = 1
  port                       = 6379
  subnet_group_name          = aws_elasticache_subnet_group.valkey[0].name
  security_group_ids         = [aws_security_group.valkey[0].id]
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
  kms_key_id                 = var.enable_kms_cmk ? var.kms_cmk_arn : null
  auto_minor_version_upgrade = true
}

# ==============================================================================
# 3. API Gateway HTTP API (throttled $default stage + 7-day access logs)
# ==============================================================================

resource "aws_cloudwatch_log_group" "apigw" {
  #checkov:skip=CKV_AWS_158:Uses free AWS-managed encryption by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_338:Retention intentionally capped at 7 days (not 1 year) per AGENTS.md Free Plan cost guardrails
  count             = var.enable_api_gateway ? 1 : 0
  name              = "/aws/apigateway/${var.project_name}-http-api"
  retention_in_days = var.cloudwatch_log_retention_days
  kms_key_id        = var.enable_kms_cmk ? var.kms_cmk_arn : null
}

resource "aws_apigatewayv2_api" "http" {
  count         = var.enable_api_gateway ? 1 : 0
  name          = "${var.project_name}-http-api"
  description   = "Starter HTTP API for OWASP API Top 10 and throttling labs."
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_stage" "default" {
  count       = var.enable_api_gateway ? 1 : 0
  api_id      = aws_apigatewayv2_api.http[0].id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = 10
    throttling_rate_limit  = 5
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.apigw[0].arn
    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      requestTime    = "$context.requestTime"
      httpMethod     = "$context.httpMethod"
      routeKey       = "$context.routeKey"
      status         = "$context.status"
      protocol       = "$context.protocol"
      responseLength = "$context.responseLength"
    })
  }
}

# ==============================================================================
# 4. Route 53 Hosted Zone (COST: $0.50/mo fixed if kept > 12 hours!)
# ==============================================================================
# Note: Alias queries targeting AWS endpoints (CloudFront, ALB) are free,
# but the hosted zone itself bills $0.50/month once kept past 12 hours.

resource "aws_route53_zone" "lab" {
  #checkov:skip=CKV2_AWS_39:Query logging disabled to avoid extra CloudWatch ingestion costs on Free Plan
  #checkov:skip=CKV2_AWS_38:DNSSEC signing applies to public hosted zones; default lab zone is private inside the VPC
  count   = var.enable_route53_zone ? 1 : 0
  name    = local.route53_zone_name
  comment = "Optional lab hosted zone ($0.50/mo fixed if kept > 12 hours)."

  dynamic "vpc" {
    for_each = var.route53_is_private ? [1] : []

    content {
      vpc_id = var.vpc_id
    }
  }
}

# ==============================================================================
# 5. Amazon Bedrock Least-Privilege IAM Policy ($0 policy; per-token usage)
# ==============================================================================

data "aws_iam_policy_document" "bedrock_invoke" {
  count = var.enable_bedrock_iam ? 1 : 0

  statement {
    sid    = "AllowInvokeApprovedModelsOnly"
    effect = "Allow"
    actions = [
      "bedrock:InvokeModel",
      "bedrock:InvokeModelWithResponseStream",
    ]
    # Scoped explicitly to approved model/inference-profile ARNs (never "*").
    resources = local.bedrock_model_arns
  }
}

resource "aws_iam_policy" "bedrock_invoke" {
  count       = var.enable_bedrock_iam ? 1 : 0
  name        = "${var.project_name}-bedrock-invoke-min"
  description = "Least-privilege policy restricting Amazon Bedrock invocation to explicit model ARNs."
  policy      = data.aws_iam_policy_document.bedrock_invoke[0].json
}
