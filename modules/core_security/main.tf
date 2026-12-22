data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  trail_name = "${var.project_name}-mgmt-trail"
  trail_arn  = "arn:${data.aws_partition.current.partition}:cloudtrail:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:trail/${local.trail_name}"
  # Global S3 bucket name scoped dynamically by account ID and region (zero hardcoded account IDs).
  cloudtrail_bucket_name = "${var.project_name}-ct-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.region}"
  log_group_name         = "/aws/${var.project_name}/core-security"
}

# ==============================================================================
# 1. Optional Customer-Managed KMS Key (OFF by default: enable_kms_cmk = false)
# ==============================================================================

data "aws_iam_policy_document" "lab_cmk_policy" {
  count = var.enable_kms_cmk ? 1 : 0

  statement {
    sid       = "EnableRootAccountPermissions"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }

  statement {
    sid    = "AllowCloudTrailEncrypt"
    effect = "Allow"
    actions = [
      "kms:GenerateDataKey*",
      "kms:DescribeKey",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid    = "AllowCloudWatchLogsEncrypt"
    effect = "Allow"
    actions = [
      "kms:Encrypt*",
      "kms:Decrypt*",
      "kms:ReEncrypt*",
      "kms:GenerateDataKey*",
      "kms:Describe*",
    ]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${data.aws_region.current.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_name}"]
    }
  }
}

resource "aws_kms_key" "lab_cmk" {
  count                   = var.enable_kms_cmk ? 1 : 0
  description             = "Optional customer-managed KMS key for ${var.project_name} security logs"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.lab_cmk_policy[0].json
}

resource "aws_kms_alias" "lab_cmk" {
  count         = var.enable_kms_cmk ? 1 : 0
  name          = "alias/${var.project_name}-core"
  target_key_id = aws_kms_key.lab_cmk[0].key_id
}

# ==============================================================================
# 2. CloudWatch Log Group (Strictly 7-day retention max)
# ==============================================================================

resource "aws_cloudwatch_log_group" "core_security" {
  #checkov:skip=CKV_AWS_158:Uses free AWS-managed encryption by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_338:Retention intentionally capped at 7 days (not 1 year) per AGENTS.md Free Plan cost guardrails
  name              = local.log_group_name
  retention_in_days = var.cloudwatch_log_retention_days
  kms_key_id        = var.enable_kms_cmk ? aws_kms_key.lab_cmk[0].arn : null
}

# ==============================================================================
# 3. SSM Parameter Store (Standard tier — Always Free, encrypted via alias/aws/ssm)
# ==============================================================================

resource "aws_ssm_parameter" "lab_environment" {
  #checkov:skip=CKV_AWS_337:Uses free AWS-managed alias/aws/ssm key by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  name        = "/lab/${var.project_name}/config/environment"
  description = "Active lab environment label (Standard tier, non-secret; encrypted with free alias/aws/ssm)."
  type        = "SecureString"
  tier        = "Standard"
  key_id      = var.enable_kms_cmk ? aws_kms_key.lab_cmk[0].arn : null
  value       = var.environment
}

resource "aws_ssm_parameter" "lab_security_baseline" {
  #checkov:skip=CKV_AWS_337:Uses free AWS-managed alias/aws/ssm key by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  name        = "/lab/${var.project_name}/config/security-baseline"
  description = "Summary of enforced baseline controls for this lab (Standard tier, non-secret; encrypted with free alias/aws/ssm)."
  type        = "SecureString"
  tier        = "Standard"
  key_id      = var.enable_kms_cmk ? aws_kms_key.lab_cmk[0].arn : null
  value       = "imdsv2-required,zero-ssh,cw-7d,cloudtrail-mgmt-only"
}

# ==============================================================================
# 4. Least-Privilege IAM Lab Roles & Policies
# ==============================================================================

data "aws_iam_policy_document" "auditor_trust" {
  statement {
    sid     = "AllowSameAccountAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}

resource "aws_iam_role" "security_auditor" {
  name                 = "${var.project_name}-security-auditor"
  description          = "Least-privilege read-only role for auditing lab security posture."
  assume_role_policy   = data.aws_iam_policy_document.auditor_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "security_auditor_permissions" {
  statement {
    sid    = "ReadOnlyAccountInventory"
    effect = "Allow"
    actions = [
      "cloudtrail:DescribeTrails",
      "ec2:DescribeInstances",
      "ec2:DescribeSecurityGroups",
      "ec2:DescribeVpcs",
      "ec2:DescribeSubnets",
      "iam:ListRoles",
      "logs:DescribeLogGroups",
      "ssm:DescribeParameters",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "ReadOnlyLabCloudTrail"
    effect = "Allow"
    actions = [
      "cloudtrail:GetTrailStatus",
      "cloudtrail:GetEventSelectors",
    ]
    resources = [local.trail_arn]
  }

  statement {
    sid    = "ReadOnlyLabIamRoles"
    effect = "Allow"
    actions = [
      "iam:GetRole",
      "iam:ListAttachedRolePolicies",
    ]
    resources = [
      "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/${var.project_name}-*",
    ]
  }

  statement {
    sid    = "ReadOnlyLabS3Posture"
    effect = "Allow"
    actions = [
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketEncryption",
      "s3:GetBucketVersioning",
    ]
    resources = [
      aws_s3_bucket.cloudtrail_logs.arn,
    ]
  }
}

resource "aws_iam_role_policy" "security_auditor" {
  name   = "${var.project_name}-security-auditor-ro"
  role   = aws_iam_role.security_auditor.id
  policy = data.aws_iam_policy_document.security_auditor_permissions.json
}

data "aws_iam_policy_document" "lab_runner_trust" {
  statement {
    sid     = "AllowLambdaAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lab_task_runner" {
  name                 = "${var.project_name}-lab-task-runner"
  description          = "Minimal scoped lab execution role for writing to the core log group and reading non-secret SSM config."
  assume_role_policy   = data.aws_iam_policy_document.lab_runner_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "lab_task_runner_permissions" {
  statement {
    sid    = "WriteCoreLogGroupOnly"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = [
      "${aws_cloudwatch_log_group.core_security.arn}:*",
    ]
  }

  statement {
    sid    = "ReadLabConfigParametersOnly"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
    ]
    resources = [
      aws_ssm_parameter.lab_environment.arn,
      aws_ssm_parameter.lab_security_baseline.arn,
    ]
  }
}

resource "aws_iam_role_policy" "lab_task_runner" {
  name   = "${var.project_name}-lab-task-runner-min"
  role   = aws_iam_role.lab_task_runner.id
  policy = data.aws_iam_policy_document.lab_task_runner_permissions.json
}

# ==============================================================================
# 5. CloudTrail (1 Multi-Region Management-Events-Only Trail) + Hardened S3
# ==============================================================================

resource "aws_s3_bucket" "cloudtrail_logs" {
  #checkov:skip=CKV_AWS_18:S3 server access logging disabled to avoid extra bucket storage costs on Free Plan
  #checkov:skip=CKV_AWS_144:Cross-region replication disabled to avoid extra S3 storage and replication costs
  #checkov:skip=CKV_AWS_145:Uses free SSE-S3 (AES256) by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV2_AWS_62:S3 event notifications not required for CloudTrail archive bucket in Free Plan lab
  bucket        = local.cloudtrail_bucket_name
  force_destroy = var.cloudtrail_force_destroy
}

resource "aws_s3_bucket_ownership_controls" "cloudtrail_logs" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "cloudtrail_logs" {
  bucket                  = aws_s3_bucket.cloudtrail_logs.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "cloudtrail_logs" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cloudtrail_logs" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.enable_kms_cmk ? "aws:kms" : "AES256"
      kms_master_key_id = var.enable_kms_cmk ? aws_kms_key.lab_cmk[0].arn : null
    }
    bucket_key_enabled = var.enable_kms_cmk
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "cloudtrail_logs" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  rule {
    id     = "expire-cloudtrail-logs-30d"
    status = "Enabled"

    filter {}

    expiration {
      days = 30
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "cloudtrail_bucket_policy" {
  statement {
    sid       = "AWSCloudTrailAclCheck"
    effect    = "Allow"
    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.cloudtrail_logs.arn]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "AWSCloudTrailWrite"
    effect    = "Allow"
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.cloudtrail_logs.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.cloudtrail_logs.arn,
      "${aws_s3_bucket.cloudtrail_logs.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "cloudtrail_logs" {
  bucket = aws_s3_bucket.cloudtrail_logs.id
  policy = data.aws_iam_policy_document.cloudtrail_bucket_policy.json

  depends_on = [
    aws_s3_bucket_public_access_block.cloudtrail_logs,
    aws_s3_bucket_ownership_controls.cloudtrail_logs,
  ]
}

resource "aws_cloudtrail" "main" {
  #checkov:skip=CKV_AWS_35:Uses free SSE-S3 (AES256) by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_252:SNS delivery omitted to keep core_security standalone and avoid extra notification overhead
  #checkov:skip=CKV2_AWS_10:CloudWatch Logs delivery omitted on trail to avoid ingestion charges beyond 5 GB Free Tier
  name                          = local.trail_name
  s3_bucket_name                = aws_s3_bucket.cloudtrail_logs.id
  include_global_service_events = true
  is_multi_region_trail         = var.cloudtrail_is_multi_region
  enable_logging                = true
  enable_log_file_validation    = true
  kms_key_id                    = var.enable_kms_cmk ? aws_kms_key.lab_cmk[0].arn : null

  # Management events ONLY — zero data events and zero Insights selectors (cost guardrail).
  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  depends_on = [aws_s3_bucket_policy.cloudtrail_logs]
}

# ==============================================================================
# 6. AWS Budgets (2 Free Budgets; email notifications skipped when blank)
# ==============================================================================

resource "aws_budgets_budget" "free_tier_tripwire" {
  name         = "${var.project_name}-free-tier-tripwire"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_free_tier_tripwire_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = var.budget_alert_email != "" ? [1] : []

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = 80
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.budget_alert_email]
    }
  }

  dynamic "notification" {
    for_each = var.budget_alert_email != "" ? [1] : []

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = 100
      threshold_type             = "PERCENTAGE"
      notification_type          = "FORECASTED"
      subscriber_email_addresses = [var.budget_alert_email]
    }
  }
}

resource "aws_budgets_budget" "credit_burn_guardrail" {
  name         = "${var.project_name}-credit-burn-guardrail"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_credit_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  dynamic "notification" {
    for_each = var.budget_alert_email != "" ? [1] : []

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = 80
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.budget_alert_email]
    }
  }

  dynamic "notification" {
    for_each = var.budget_alert_email != "" ? [1] : []

    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = 100
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.budget_alert_email]
    }
  }
}

# ==============================================================================
# 7. AWS Resource Explorer (Free asset inventory for shadow-resource discovery)
# ==============================================================================

resource "aws_resourceexplorer2_index" "local" {
  type = "LOCAL"
}

resource "aws_resourceexplorer2_view" "default" {
  name         = "${var.project_name}-default-view"
  default_view = true

  depends_on = [aws_resourceexplorer2_index.local]
}

# Note on AWS Shield Standard:
# Shield Standard is automatically enabled for all AWS accounts at $0/month
# for Layer 3/4 DDoS protection. No Terraform resource is required or created.
