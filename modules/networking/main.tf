data "aws_availability_zones" "available" {
  #checkov:skip=CKV_AWS_394:Uses slice(..., 0, 2) to pin subnet count to 2 AZs without hardcoding region-specific zone IDs so ap-southeast-2/ap-south-1 switching works
  state = "available"
}

data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# ==============================================================================
# 1. VPC & Hardened Default Security Group ($0/month)
# ==============================================================================

resource "aws_vpc" "main" {
  #checkov:skip=CKV2_AWS_11:VPC Flow Logs gated behind enable_vpc_flow_logs = false to stay inside 5 GB CloudWatch Free Tier
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

# Adopt and lock down the VPC's built-in default security group (zero ingress, zero egress).
# Forces every workload to attach an explicit, least-privilege security group instead.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-default-sg-locked"
  }
}

# ==============================================================================
# 2. Internet Gateway & Subnets (2 Public + 2 Private across 2 AZs)
# ==============================================================================

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false # Prevents accidental paid Public IPv4 allocation

  tags = {
    Name = "${var.project_name}-public-${local.azs[count.index]}"
    Tier = "public"
  }
}

resource "aws_subnet" "private" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-${local.azs[count.index]}"
    Tier = "private"
  }
}

# ==============================================================================
# 3. Route Tables (Public -> IGW; Private isolated with NO NAT Gateway)
# ==============================================================================

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-public-rt"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# ==============================================================================
# 4. Free Gateway VPC Endpoints (S3 + DynamoDB — $0/month, private AWS backbone)
# ==============================================================================

resource "aws_vpc_endpoint" "s3" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  # Default open endpoint policy is used intentionally here.
  # Optional hardening example (restricts to lab buckets only):
  # policy = jsonencode({
  #   Version = "2012-10-17"
  #   Statement = [{
  #     Effect    = "Allow"
  #     Principal = "*"
  #     Action    = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
  #     Resource  = [
  #       "arn:aws:s3:::${var.project_name}-*",
  #       "arn:aws:s3:::${var.project_name}-*/*"
  #     ]
  #   }]
  # })
  # NOTE: If you later run EC2 inside a private subnet with NAT, do NOT block
  # Ubuntu apt mirror S3 buckets in the endpoint policy or package updates fail.

  tags = {
    Name = "${var.project_name}-s3-gw-vpce"
  }
}

resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = aws_vpc.main.id
  service_name      = "com.amazonaws.${data.aws_region.current.region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [aws_route_table.private.id]

  tags = {
    Name = "${var.project_name}-dynamodb-gw-vpce"
  }
}

# ==============================================================================
# 5. Optional VPC Flow Logs (OFF by default: enable_vpc_flow_logs = false)
# ==============================================================================

resource "aws_cloudwatch_log_group" "flow_logs" {
  #checkov:skip=CKV_AWS_158:Uses free AWS-managed encryption by default unless enable_kms_cmk is enabled to avoid ~$1/mo CMK cost
  #checkov:skip=CKV_AWS_338:Retention intentionally capped at 7 days (not 1 year) per AGENTS.md Free Plan cost guardrails
  count             = var.enable_vpc_flow_logs ? 1 : 0
  name              = "/aws/${var.project_name}/vpc-flow-logs"
  retention_in_days = var.cloudwatch_log_retention_days
  kms_key_id        = var.enable_kms_cmk ? var.kms_cmk_arn : null
}

data "aws_iam_policy_document" "flow_logs_trust" {
  count = var.enable_vpc_flow_logs ? 1 : 0

  statement {
    sid     = "AllowVpcFlowLogsAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "flow_logs" {
  count              = var.enable_vpc_flow_logs ? 1 : 0
  name               = "${var.project_name}-vpc-flow-logs"
  description        = "Least-privilege role allowing VPC Flow Logs to publish to the 7-day lab log group."
  assume_role_policy = data.aws_iam_policy_document.flow_logs_trust[0].json
}

data "aws_iam_policy_document" "flow_logs_permissions" {
  count = var.enable_vpc_flow_logs ? 1 : 0

  statement {
    sid    = "PublishVpcFlowLogsOnly"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams",
    ]
    resources = [
      "${aws_cloudwatch_log_group.flow_logs[0].arn}:*",
      aws_cloudwatch_log_group.flow_logs[0].arn,
    ]
  }
}

resource "aws_iam_role_policy" "flow_logs" {
  count  = var.enable_vpc_flow_logs ? 1 : 0
  name   = "${var.project_name}-vpc-flow-logs-cw"
  role   = aws_iam_role.flow_logs[0].id
  policy = data.aws_iam_policy_document.flow_logs_permissions[0].json
}

resource "aws_flow_log" "main" {
  count           = var.enable_vpc_flow_logs ? 1 : 0
  iam_role_arn    = aws_iam_role.flow_logs[0].arn
  log_destination = aws_cloudwatch_log_group.flow_logs[0].arn
  traffic_type    = "ALL"
  vpc_id          = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-vpc-flow-log"
  }
}
