data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  edge_bucket_name     = "${var.project_name}-edge-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.region}"
  pipeline_bucket_name = "${var.project_name}-pipe-${data.aws_caller_identity.current.account_id}-${data.aws_region.current.region}"
  # Glue Data Catalog database names require lowercase letters, numbers, and underscores (no hyphens).
  glue_db_name = replace("${var.project_name}_security_logs", "-", "_")
}

# ==============================================================================
# 1. Amazon ECR Public Repository (MUST use aws.us_east_1 provider alias)
# ==============================================================================
# Always Free tier allowances: 50 GB storage, 500 GB/mo anonymous pull data
# transfer, and 5 TB/mo authenticated pull data transfer.

resource "aws_ecrpublic_repository" "lab" {
  provider        = aws.us_east_1
  repository_name = "${var.project_name}-scanner"

  catalog_data {
    about_text        = "Public container repository placeholder for AWS Free Plan security lab tooling."
    architectures     = ["x86-64"]
    operating_systems = ["Linux"]
  }
}

# ==============================================================================
# 2. Private S3 Static Origin + CloudFront Distribution with OAC
# ==============================================================================
# Note: In the AWS Console, CloudFront also offers a flat-rate $0/mo Free plan
# with managed WAF/DDoS bundled for eligible starter distributions.

resource "aws_s3_bucket" "edge_origin" {
  #checkov:skip=CKV_AWS_18:S3 server access logging disabled to avoid extra bucket storage costs on Free Plan
  #checkov:skip=CKV_AWS_144:Cross-region replication disabled to avoid extra S3 storage and replication costs
  #checkov:skip=CKV_AWS_145:Uses free SSE-S3 (AES256) by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV2_AWS_62:S3 event notifications not required for static CloudFront origin bucket in lab
  bucket        = local.edge_bucket_name
  force_destroy = var.s3_force_destroy
}

resource "aws_s3_bucket_ownership_controls" "edge_origin" {
  bucket = aws_s3_bucket.edge_origin.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "edge_origin" {
  bucket                  = aws_s3_bucket.edge_origin.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "edge_origin" {
  bucket = aws_s3_bucket.edge_origin.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "edge_origin" {
  bucket = aws_s3_bucket.edge_origin.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.enable_kms_cmk ? "aws:kms" : "AES256"
      kms_master_key_id = var.enable_kms_cmk ? var.kms_cmk_arn : null
    }
    bucket_key_enabled = var.enable_kms_cmk
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "edge_origin" {
  bucket = aws_s3_bucket.edge_origin.id

  rule {
    id     = "cleanup-old-versions-and-uploads"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_cloudfront_origin_access_control" "s3" {
  name                              = "${var.project_name}-s3-oac"
  description                       = "SigV4 Origin Access Control allowing CloudFront to read private S3 origin objects."
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_distribution" "edge" {
  #checkov:skip=CKV_AWS_68:WAFv2 Web ACL omitted to avoid extra monthly WAF charges outside the console $0/mo flat-rate bundle
  #checkov:skip=CKV_AWS_86:CloudFront access logging disabled to avoid extra S3 log storage costs on Free Plan
  #checkov:skip=CKV_AWS_310:Origin failover requires a second S3 bucket; omitted for single-bucket Free Plan lab
  #checkov:skip=CKV_AWS_374:Geo restriction omitted for open lab accessibility; add whitelist in production
  #checkov:skip=CKV_AWS_174:Default *.cloudfront.net certificate does not allow setting TLSv1.2_2021 minimum_protocol_version without a custom ACM cert
  #checkov:skip=CKV2_AWS_42:Uses free default *.cloudfront.net certificate because custom SSL/ACM requires a domain and Route 53 zone ($0.50/mo)
  #checkov:skip=CKV2_AWS_47:WAFv2 Web ACL omitted to avoid extra monthly WAF charges outside the console $0/mo flat-rate bundle
  #checkov:skip=CKV2_AWS_32:Response headers policy IS attached via AWS-managed Managed-SecurityHeadersPolicy UUID (67f7725c-6f97-4210-82d7-5512b31e9d03); Checkov graph only checks local policy resources
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "${var.project_name} private S3 edge distribution (OAC + Security Headers)"
  default_root_object = "index.html"
  price_class         = "PriceClass_100"

  origin {
    domain_name              = aws_s3_bucket.edge_origin.bucket_regional_domain_name
    origin_id                = "private-s3-origin"
    origin_access_control_id = aws_cloudfront_origin_access_control.s3.id
  }

  default_cache_behavior {
    target_origin_id       = "private-s3-origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    # AWS-managed policies: CachingOptimized & SecurityHeadersPolicy
    cache_policy_id            = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    response_headers_policy_id = "67f7725c-6f97-4210-82d7-5512b31e9d03"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

data "aws_iam_policy_document" "edge_origin_policy" {
  statement {
    sid       = "AllowCloudFrontServicePrincipalReadOnly"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.edge_origin.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.edge.arn]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.edge_origin.arn,
      "${aws_s3_bucket.edge_origin.arn}/*",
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

resource "aws_s3_bucket_policy" "edge_origin" {
  bucket = aws_s3_bucket.edge_origin.id
  policy = data.aws_iam_policy_document.edge_origin_policy.json

  depends_on = [
    aws_s3_bucket_public_access_block.edge_origin,
    aws_s3_bucket_ownership_controls.edge_origin,
  ]
}

# ==============================================================================
# 3. CodeBuild Minimal Skeleton (100 build-minutes/mo Always Free; $0 idle)
# ==============================================================================

resource "aws_cloudwatch_log_group" "codebuild" {
  #checkov:skip=CKV_AWS_158:Uses free AWS-managed encryption by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_338:Retention intentionally capped at 7 days (not 1 year) per AGENTS.md Free Plan cost guardrails
  name              = "/aws/codebuild/${var.project_name}-sec-check"
  retention_in_days = var.cloudwatch_log_retention_days
  kms_key_id        = var.enable_kms_cmk ? var.kms_cmk_arn : null
}

data "aws_iam_policy_document" "codebuild_trust" {
  statement {
    sid     = "AllowCodeBuildAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["codebuild.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "codebuild" {
  name                 = "${var.project_name}-codebuild-role"
  description          = "Least-privilege role for the starter security-check CodeBuild project."
  assume_role_policy   = data.aws_iam_policy_document.codebuild_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "codebuild_permissions" {
  statement {
    sid    = "WriteCodeBuildLogGroupOnly"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${aws_cloudwatch_log_group.codebuild.arn}:*"]
  }

  dynamic "statement" {
    for_each = var.enable_codepipeline ? [1] : []

    content {
      sid    = "AccessPipelineArtifactsOnly"
      effect = "Allow"
      actions = [
        "s3:GetObject",
        "s3:GetObjectVersion",
        "s3:PutObject",
      ]
      resources = ["${aws_s3_bucket.pipeline_artifacts[0].arn}/*"]
    }
  }
}

resource "aws_iam_role_policy" "codebuild" {
  name   = "${var.project_name}-codebuild-min"
  role   = aws_iam_role.codebuild.id
  policy = data.aws_iam_policy_document.codebuild_permissions.json
}

resource "aws_codebuild_project" "sec_check" {
  #checkov:skip=CKV_AWS_147:Uses AWS-managed default encryption when enable_kms_cmk is false to avoid ~$1/mo CMK cost
  name           = "${var.project_name}-sec-check"
  description    = "Minimal security-check build project skeleton (AL2023 standard 6.0, $0 when idle)."
  service_role   = aws_iam_role.codebuild.arn
  build_timeout  = 10
  encryption_key = var.enable_kms_cmk ? var.kms_cmk_arn : null

  artifacts {
    type = "NO_ARTIFACTS"
  }

  environment {
    compute_type    = "BUILD_GENERAL1_SMALL"
    image           = "aws/codebuild/amazonlinux-x86_64-standard:6.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false
  }

  source {
    type      = "NO_SOURCE"
    buildspec = <<-EOT
      version: 0.2
      phases:
        build:
          commands:
            - echo "AWS Free Plan CodeBuild skeleton verified."
    EOT
  }

  logs_config {
    cloudwatch_logs {
      group_name = aws_cloudwatch_log_group.codebuild.name
      status     = "ENABLED"
    }
  }
}

# ==============================================================================
# 4. CodePipeline V1 Skeleton (OFF by default: enable_codepipeline = false)
# ==============================================================================
# Pricing note: V1 includes 1 free active pipeline/month. V2 bills per action
# execution minute beyond free allowance, so this module pins pipeline_type = "V1".

resource "aws_s3_bucket" "pipeline_artifacts" {
  #checkov:skip=CKV_AWS_18:S3 server access logging disabled to avoid extra bucket storage costs on Free Plan
  #checkov:skip=CKV_AWS_144:Cross-region replication disabled to avoid extra S3 storage and replication costs
  #checkov:skip=CKV_AWS_145:Uses free SSE-S3 (AES256) by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV2_AWS_62:S3 event notifications not required for CodePipeline artifact bucket
  count         = var.enable_codepipeline ? 1 : 0
  bucket        = local.pipeline_bucket_name
  force_destroy = var.s3_force_destroy
}

resource "aws_s3_bucket_ownership_controls" "pipeline_artifacts" {
  count  = var.enable_codepipeline ? 1 : 0
  bucket = aws_s3_bucket.pipeline_artifacts[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "pipeline_artifacts" {
  count                   = var.enable_codepipeline ? 1 : 0
  bucket                  = aws_s3_bucket.pipeline_artifacts[0].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "pipeline_artifacts" {
  count  = var.enable_codepipeline ? 1 : 0
  bucket = aws_s3_bucket.pipeline_artifacts[0].id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "pipeline_artifacts" {
  count  = var.enable_codepipeline ? 1 : 0
  bucket = aws_s3_bucket.pipeline_artifacts[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.enable_kms_cmk ? "aws:kms" : "AES256"
      kms_master_key_id = var.enable_kms_cmk ? var.kms_cmk_arn : null
    }
    bucket_key_enabled = var.enable_kms_cmk
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "pipeline_artifacts" {
  count  = var.enable_codepipeline ? 1 : 0
  bucket = aws_s3_bucket.pipeline_artifacts[0].id

  rule {
    id     = "expire-pipeline-artifacts-14d"
    status = "Enabled"

    filter {}

    expiration {
      days = 14
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

data "aws_iam_policy_document" "codepipeline_trust" {
  count = var.enable_codepipeline ? 1 : 0

  statement {
    sid     = "AllowCodePipelineAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["codepipeline.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "codepipeline" {
  count                = var.enable_codepipeline ? 1 : 0
  name                 = "${var.project_name}-codepipeline-role"
  description          = "Least-privilege role for the optional CodePipeline V1 skeleton."
  assume_role_policy   = data.aws_iam_policy_document.codepipeline_trust[0].json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "codepipeline_permissions" {
  count = var.enable_codepipeline ? 1 : 0

  statement {
    sid    = "PipelineArtifactBucketOnly"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:GetBucketVersioning",
      "s3:PutObject",
      "s3:PutObjectAcl",
    ]
    resources = [
      aws_s3_bucket.pipeline_artifacts[0].arn,
      "${aws_s3_bucket.pipeline_artifacts[0].arn}/*",
    ]
  }

  statement {
    sid    = "StartLabCodeBuildOnly"
    effect = "Allow"
    actions = [
      "codebuild:BatchGetBuilds",
      "codebuild:StartBuild",
    ]
    resources = [aws_codebuild_project.sec_check.arn]
  }
}

resource "aws_iam_role_policy" "codepipeline" {
  count  = var.enable_codepipeline ? 1 : 0
  name   = "${var.project_name}-codepipeline-min"
  role   = aws_iam_role.codepipeline[0].id
  policy = data.aws_iam_policy_document.codepipeline_permissions[0].json
}

resource "aws_codepipeline" "lab" {
  #checkov:skip=CKV_AWS_219:Artifact store uses free SSE-S3 (AES256) when enable_kms_cmk is false to avoid ~$1/mo CMK cost
  count          = var.enable_codepipeline ? 1 : 0
  name           = "${var.project_name}-sec-pipeline"
  role_arn       = aws_iam_role.codepipeline[0].arn
  pipeline_type  = "V1"
  execution_mode = "SUPERSEDED"

  artifact_store {
    location = aws_s3_bucket.pipeline_artifacts[0].bucket
    type     = "S3"

    dynamic "encryption_key" {
      for_each = var.enable_kms_cmk ? [1] : []

      content {
        id   = var.kms_cmk_arn
        type = "KMS"
      }
    }
  }

  stage {
    name = "Source"

    action {
      name             = "S3Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "S3"
      version          = "1"
      output_artifacts = ["source_output"]

      configuration = {
        S3Bucket             = aws_s3_bucket.pipeline_artifacts[0].bucket
        S3ObjectKey          = "source.zip"
        PollForSourceChanges = "false"
      }
    }
  }

  stage {
    name = "Build"

    action {
      name            = "SecurityCheck"
      category        = "Build"
      owner           = "AWS"
      provider        = "CodeBuild"
      version         = "1"
      input_artifacts = ["source_output"]

      configuration = {
        ProjectName = aws_codebuild_project.sec_check.name
      }
    }
  }
}

# ==============================================================================
# 5. AWS Glue Data Catalog Database ONLY ($0 within 1M objects / 1M requests)
# ==============================================================================

resource "aws_glue_catalog_database" "security_logs" {
  name        = local.glue_db_name
  description = "Metadata-only catalog database for security log schemas (no crawlers or ETL jobs)."
}

# ==============================================================================
# 6. Optional / Legacy / Usage-Based Services (ALL default: false)
# ==============================================================================

# SimpleDB NOTE:
# `aws_simpledb_domain` was REMOVED in hashicorp/aws v6.0 because AWS SDK for Go v2
# dropped SimpleDB support. Do NOT add a SimpleDB resource here; documented in
# docs/SERVICE_MAP.md as legacy/excluded from Terraform v6.

resource "aws_amplify_app" "lab" {
  count       = var.enable_amplify ? 1 : 0
  name        = "${var.project_name}-amplify-shell"
  description = "Optional Amplify shell — connect GitHub repository/OAuth manually in the AWS Console."
}

resource "aws_swf_domain" "lab" {
  count                                       = var.enable_swf ? 1 : 0
  name                                        = "${var.project_name}-swf-domain"
  description                                 = "Optional legacy SWF domain — prefer Step Functions Standard for new security workflows."
  workflow_execution_retention_period_in_days = "7"
}

resource "aws_prometheus_workspace" "lab" {
  # Cost warning: Managed Prometheus bills by ingested samples/queries; managed collectors cost ~$0.04/collector-hour if added.
  count = var.enable_managed_prometheus ? 1 : 0
  alias = "${var.project_name}-amp"
}
