# ==============================================================================
# COST WARNING — LAYER 2 (CREDIT-FUNDED, OFF BY DEFAULT: enable_ec2_ssm = false)
# ==============================================================================
# Leaving this module enabled consumes AWS Free Plan credits continuously:
#   - EC2 t3.micro compute (~$0.010-$0.013/hr depending on region)
#   - EBS gp3 8 GB root volume (~$0.64-$0.77/mo)
#   - Public IPv4 address (~$0.005/hr = ~$3.60/mo) when enable_nat = false
# Toggle `enable_ec2_ssm = false` in terraform.tfvars and re-apply after each lab!
# ==============================================================================

data "aws_partition" "current" {}
data "aws_region" "current" {}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = [var.ubuntu_ami_owner_id] # Canonical official AWS account ID

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ==============================================================================
# 1. SSM IAM Instance Profile (Reuse existing "Terraform" or create fresh)
# ==============================================================================

data "aws_iam_instance_profile" "ssm_profile" {
  count = var.create_ssm_instance_profile ? 0 : 1
  name  = var.existing_ssm_instance_profile_name
}

data "aws_iam_policy_document" "ec2_assume_role" {
  count = var.create_ssm_instance_profile ? 1 : 0

  statement {
    sid     = "AllowEc2AssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ssm" {
  count                = var.create_ssm_instance_profile ? 1 : 0
  name                 = "${var.project_name}-ec2-ssm-role"
  description          = "Least-privilege role enabling AWS SSM Session Manager access without SSH."
  assume_role_policy   = data.aws_iam_policy_document.ec2_assume_role[0].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  count      = var.create_ssm_instance_profile ? 1 : 0
  role       = aws_iam_role.ssm[0].name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ssm" {
  count = var.create_ssm_instance_profile ? 1 : 0
  name  = "${var.project_name}-ec2-ssm-profile"
  role  = aws_iam_role.ssm[0].name
}

locals {
  instance_profile_name = var.create_ssm_instance_profile ? aws_iam_instance_profile.ssm[0].name : data.aws_iam_instance_profile.ssm_profile[0].name
  subnet_placement      = var.enable_nat ? "private" : "public"
}

# ==============================================================================
# 2. Zero-Inbound Security Group (standalone AWS Provider v6 egress rule)
# ==============================================================================

resource "aws_security_group" "ssm_ec2" {
  name        = "${var.project_name}-hardened-ssm-ec2-sg"
  description = "Zero inbound rules; HTTPS outbound only for SSM and OS updates"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.project_name}-hardened-ssm-ec2-sg"
  }
}

resource "aws_vpc_security_group_egress_rule" "https_only" {
  security_group_id = aws_security_group.ssm_ec2.id
  description       = "HTTPS outbound for AWS SSM Session Manager and Ubuntu OS updates"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# ==============================================================================
# 3. Hardened Ubuntu 24.04 t3.micro (Zero SSH keys, IMDSv2 required, encrypted EBS)
# ==============================================================================

resource "aws_instance" "ssm_lab" {
  #checkov:skip=CKV_AWS_126:Detailed monitoring disabled to avoid extra CloudWatch cost
  #checkov:skip=CKV_AWS_88:Temporary Public IPv4 assigned only when enable_nat = false so SSM works without paying ~$36+/mo for NAT Gateway; SG enforces zero inbound rules
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  ebs_optimized               = true
  subnet_id                   = var.enable_nat ? var.private_subnet_ids[0] : var.public_subnet_ids[0]
  associate_public_ip_address = !var.enable_nat
  iam_instance_profile        = local.instance_profile_name
  vpc_security_group_ids      = [aws_security_group.ssm_ec2.id]

  # Enforce IMDSv2 to mitigate SSRF credential theft against instance metadata.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  # Uses free AWS-managed aws/ebs encryption by default unless enable_kms_cmk is enabled.
  root_block_device {
    volume_type           = "gp3"
    volume_size           = 8
    encrypted             = true
    kms_key_id            = var.enable_kms_cmk ? var.kms_cmk_arn : null
    delete_on_termination = true
  }

  tags = {
    Name        = "${var.project_name}-ssm-lab-ec2"
    Environment = var.environment
    AccessMode  = "ssm-only-no-ssh"
  }
}
