# Project Rules: AWS Free Plan (2026) Security & Terraform Lab

## Safety & Execution Rules
- NEVER run `terraform apply`, `terraform destroy`, or any mutating AWS CLI command (`create`, `delete`, `put`, `terminate`). Only run read-only checks (`terraform fmt`, `terraform validate`, `checkov`, `trivy`, `tflint`).
- NEVER create or enable AWS Organizations, IAM Identity Center (SSO), Security Hub, Control Tower, GuardDuty, CodeArtifact, or long-lived IAM access keys.
- NEVER hardcode AWS account IDs, secrets, keys, or passwords. Use variables or SSM Parameter Store (Standard tier only).
- NEVER fabricate tool output or claim a scan passed unless you actually executed it in this session and pasted the real summary.

## AWS Cost & Architecture Guardrails
- Follow the 2026 AWS credit-based Free Plan model (Always Free monthly services vs $200 credit-funded labs).
- Every paid or credit-consuming resource (EC2, EBS, Public IPv4, NAT Gateway, ALB, EKS, RDS, ElastiCache, API Gateway, Route 53 Hosted Zone, Bedrock) MUST be gated behind a boolean variable defaulting to `false` in `terraform.tfvars`.
- Always use free AWS-managed KMS keys by default; never create customer-managed KMS keys unless gated behind a `false` flag.
- Always set CloudWatch Log Group retention to 7 days and avoid CloudTrail data events or Insights.
- Always include an aliased `aws.us_east_1` provider for `aws_ecrpublic_repository`.

## Security Baseline (Inherited from semgrep-lab)
- Terraform `required_version = ">= 1.11"`, `hashicorp/aws` version `~> 6.75`.
- S3 backend template must use `use_lockfile = true` (no DynamoDB lock table).
- EC2 instances must enforce IMDSv2 (`http_tokens = "required"`), `ebs_optimized = true`, encrypted root block devices, zero inbound security group rules, and TCP 443 egress only for SSM.
- Default to referencing the existing IAM instance profile via `data "aws_iam_instance_profile"` (variable `existing_ssm_instance_profile_name`, default `"Terraform"`), with an optional boolean to create a fresh SSM role if the user uses a different account.
- Document every Checkov skip cleanly on the exact resource line using `#checkov:skip=<ID>:<clear cost/lab justification>`.

## Workflow & Teaching Style
- Build ONE module at a time, then pause and wait for my approval before starting the next module.
- Explain every created resource briefly in plain English (what it does, why a cybersecurity engineer uses it, and its Free Plan cost status) because I have strong security interest and limited coding background.
