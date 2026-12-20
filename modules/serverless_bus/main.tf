data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  lambda_name = "${var.project_name}-health-check"
  # X-Ray sampling rule names are capped at 32 characters by AWS.
  xray_rule_name = substr("${var.project_name}-low-rate", 0, 32)
}

# ==============================================================================
# 1. Packaging & Lambda Function (Always Free tier, active X-Ray tracing)
# ==============================================================================

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/src/handler.py"
  output_path = "${path.module}/.build/handler.zip"
}

resource "aws_cloudwatch_log_group" "lambda" {
  #checkov:skip=CKV_AWS_158:Uses free AWS-managed encryption by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_338:Retention intentionally capped at 7 days (not 1 year) per AGENTS.md Free Plan cost guardrails
  name              = "/aws/lambda/${local.lambda_name}"
  retention_in_days = var.cloudwatch_log_retention_days
  kms_key_id        = var.enable_kms_cmk ? var.kms_cmk_arn : null
}

data "aws_iam_policy_document" "lambda_trust" {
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

resource "aws_iam_role" "lambda_exec" {
  name                 = "${var.project_name}-health-lambda-role"
  description          = "Least-privilege execution role for the health-check starter Lambda."
  assume_role_policy   = data.aws_iam_policy_document.lambda_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "lambda_permissions" {
  statement {
    sid    = "WriteOwnLogGroupOnly"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  statement {
    sid    = "PublishXRayTraces"
    effect = "Allow"
    actions = [
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "lambda_exec" {
  name   = "${var.project_name}-health-lambda-min"
  role   = aws_iam_role.lambda_exec.id
  policy = data.aws_iam_policy_document.lambda_permissions.json
}

resource "aws_lambda_function" "health" {
  #checkov:skip=CKV_AWS_115:Reserved concurrency intentionally unset so new/Free Plan accounts avoid hitting the 100-unreserved-pool quota
  #checkov:skip=CKV_AWS_116:DLQ omitted on synchronous health-check starter Lambda to keep architecture minimal
  #checkov:skip=CKV_AWS_117:VPC attachment omitted to avoid paid NAT Gateway or Interface Endpoint costs for outbound AWS API access
  #checkov:skip=CKV_AWS_272:Code signing skipped for minimal local lab handler; enable AWS Signer in production pipelines
  #checkov:skip=CKV_AWS_173:Environment variable holds only non-secret lab label; CMK encryption skipped to avoid ~$1/mo cost
  function_name    = local.lambda_name
  role             = aws_iam_role.lambda_exec.arn
  runtime          = "python3.13"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  timeout          = 10
  memory_size      = 128

  tracing_config {
    mode = "Active"
  }

  environment {
    variables = {
      LAB_ENVIRONMENT = var.environment
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda]
}

# ==============================================================================
# 2. SQS Queue + Dead-Letter Queue (SSE-SQS managed encryption — $0/month)
# ==============================================================================

resource "aws_sqs_queue" "dlq" {
  name                      = "${var.project_name}-events-dlq"
  message_retention_seconds = 604800 # 7 days
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "events" {
  name                      = "${var.project_name}-events-queue"
  message_retention_seconds = 345600 # 4 days
  sqs_managed_sse_enabled   = true

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = 3
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.events.arn]
  })
}

# ==============================================================================
# 3. SNS Topic (NO alias/aws/sns — blocks EventBridge & CW Alarms!)
# ==============================================================================

resource "aws_sns_topic" "alerts" {
  #checkov:skip=CKV_AWS_26:Unencrypted when enable_kms_cmk is false because AWS-managed alias/aws/sns blocks EventBridge and CloudWatch Alarms from publishing; CMK costs ~$1/mo
  name              = "${var.project_name}-security-alerts"
  kms_master_key_id = var.enable_kms_cmk ? var.kms_cmk_arn : null
}

# ==============================================================================
# 4. EventBridge Custom Event Bus + Starter Rule ($0 idle)
# ==============================================================================
# Cost note: AWS management events on the `default` bus are free, and
# EventBridge Scheduler includes 14M free invocations/month. Custom events
# published to a custom bus cost $1.00/M (idle bus = $0/month).

resource "aws_cloudwatch_event_bus" "security" {
  name = "${var.project_name}-security-bus"
}

resource "aws_cloudwatch_event_rule" "security_finding_starter" {
  name           = "${var.project_name}-finding-starter"
  description    = "Starter rule routing synthetic lab.security events to the SQS queue."
  event_bus_name = aws_cloudwatch_event_bus.security.name

  event_pattern = jsonencode({
    source = ["lab.security"]
  })
}

resource "aws_cloudwatch_event_target" "to_sqs" {
  rule           = aws_cloudwatch_event_rule.security_finding_starter.name
  event_bus_name = aws_cloudwatch_event_bus.security.name
  target_id      = "send-to-security-events-sqs"
  arn            = aws_sqs_queue.events.arn
}

data "aws_iam_policy_document" "sqs_allow_eventbridge" {
  statement {
    sid       = "AllowEventBridgeRuleSendMessage"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.events.arn]

    principals {
      type        = "Service"
      identifiers = ["events.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_cloudwatch_event_rule.security_finding_starter.arn]
    }
  }
}

resource "aws_sqs_queue_policy" "allow_eventbridge" {
  queue_url = aws_sqs_queue.events.id
  policy    = data.aws_iam_policy_document.sqs_allow_eventbridge.json
}

# ==============================================================================
# 5. Step Functions (STANDARD) — 7-day ERROR logging + X-Ray tracing
# ==============================================================================

resource "aws_cloudwatch_log_group" "sfn" {
  #checkov:skip=CKV_AWS_158:Uses free AWS-managed encryption by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_338:Retention intentionally capped at 7 days (not 1 year) per AGENTS.md Free Plan cost guardrails
  # `/aws/vendedlogs/states/` prefix is recommended by AWS for Step Functions log delivery.
  name              = "/aws/vendedlogs/states/${var.project_name}-security-workflow"
  retention_in_days = var.cloudwatch_log_retention_days
  kms_key_id        = var.enable_kms_cmk ? var.kms_cmk_arn : null
}

data "aws_iam_policy_document" "sfn_trust" {
  statement {
    sid     = "AllowStepFunctionsAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["states.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "sfn" {
  name                 = "${var.project_name}-sfn-workflow-role"
  description          = "Least-privilege role for the starter Step Functions Standard workflow."
  assume_role_policy   = data.aws_iam_policy_document.sfn_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "sfn_permissions" {
  statement {
    sid       = "InvokeHealthLambdaOnly"
    effect    = "Allow"
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.health.arn]
  }

  statement {
    sid    = "ManageLogDelivery"
    effect = "Allow"
    actions = [
      "logs:CreateLogDelivery",
      "logs:GetLogDelivery",
      "logs:UpdateLogDelivery",
      "logs:DeleteLogDelivery",
      "logs:ListLogDeliveries",
      "logs:PutResourcePolicy",
      "logs:DescribeResourcePolicies",
      "logs:DescribeLogGroups",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "PublishXRayTraces"
    effect = "Allow"
    actions = [
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords",
      "xray:GetSamplingRules",
      "xray:GetSamplingTargets",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "sfn" {
  name   = "${var.project_name}-sfn-workflow-min"
  role   = aws_iam_role.sfn.id
  policy = data.aws_iam_policy_document.sfn_permissions.json
}

resource "aws_sfn_state_machine" "security_workflow" {
  #checkov:skip=CKV_AWS_285:Logs ERROR-level events with include_execution_data = false to avoid leaking payloads and stay inside 5 GB CloudWatch Free Tier
  name     = "${var.project_name}-security-workflow"
  role_arn = aws_iam_role.sfn.arn
  type     = "STANDARD"

  definition = jsonencode({
    Comment = "Starter Standard workflow invoking the lab health-check Lambda."
    StartAt = "CheckHealth"
    States = {
      CheckHealth = {
        Type     = "Task"
        Resource = aws_lambda_function.health.arn
        Next     = "Done"
      }
      Done = {
        Type = "Succeed"
      }
    }
  })

  logging_configuration {
    log_destination        = "${aws_cloudwatch_log_group.sfn.arn}:*"
    include_execution_data = false
    level                  = "ERROR"
  }

  tracing_configuration {
    enabled = true
  }
}

# ==============================================================================
# 6. Cognito User Pool (ESSENTIALS tier — NEVER PLUS; zero paid add-ons)
# ==============================================================================

resource "aws_cognito_user_pool" "lab" {
  name                = "${var.project_name}-user-pool"
  user_pool_tier      = "ESSENTIALS" # Free MAU allowance; never use PLUS
  deletion_protection = "INACTIVE"   # Keeps lab teardown clean

  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]
  mfa_configuration        = "OPTIONAL"

  software_token_mfa_configuration {
    enabled = true
  }

  password_policy {
    minimum_length                   = 12
    require_lowercase                = true
    require_uppercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 7
  }
}

# ==============================================================================
# 7. DynamoDB Table (Provisioned 5/5 within 25/25 Always Free; PITR optional)
# ==============================================================================

resource "aws_dynamodb_table" "lab_state" {
  #checkov:skip=CKV_AWS_28:PITR gated behind enable_dynamodb_pitr = false because PITR is billed per GB-month
  #checkov:skip=CKV_AWS_119:Uses free AWS-managed SSE by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV2_AWS_16:Auto Scaling intentionally disabled so capacity stays capped at 5/5 inside the 25/25 Always Free limit
  name                        = "${var.project_name}-security-events"
  billing_mode                = "PROVISIONED"
  read_capacity               = 5
  write_capacity              = 5
  hash_key                    = "event_id"
  deletion_protection_enabled = false

  attribute {
    name = "event_id"
    type = "S"
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = var.enable_kms_cmk ? var.kms_cmk_arn : null
  }

  point_in_time_recovery {
    enabled = var.enable_dynamodb_pitr
  }
}

# ==============================================================================
# 8. AWS X-Ray Low-Rate Sampling Rule (stays inside 100k traces/month Free Tier)
# ==============================================================================

resource "aws_xray_sampling_rule" "lab_low_rate" {
  rule_name      = local.xray_rule_name
  priority       = 1000
  version        = 1
  reservoir_size = 1
  fixed_rate     = 0.05 # 5% sampling rate to stay well under 100k free traces/mo
  url_path       = "*"
  host           = "*"
  http_method    = "*"
  service_type   = "*"
  service_name   = "*"
  resource_arn   = "*"
}
