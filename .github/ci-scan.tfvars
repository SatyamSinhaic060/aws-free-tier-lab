# Strictly dummy non-secret values used ONLY by offline CI scanning
# so Trivy evaluates Layer 2 modules instead of skipping count = 0 blocks.

aws_region         = "ap-southeast-2"
budget_alert_email = "ci-scan@example.com"

# Layer 1 (Always-Free Core)
enable_core_security  = true
enable_networking     = true
enable_serverless_bus = true
enable_devops_edge    = true
enable_codepipeline   = true

# Layer 2 (toggled ON only for static analysis — never applied in CI)
enable_ec2_ssm     = true
enable_nat         = true
enable_alb         = true
enable_eks         = true
enable_data_ai_lab = true
enable_rds         = true
enable_elasticache = true
enable_api_gateway = true
enable_route53_zone = true
enable_bedrock_iam = true

# Safe RFC 5737 documentation IP for static ALB scan
alb_allowed_cidrs = ["203.0.113.10/32"]

# Dummy placeholder only (variable is ephemeral = true; never used on AWS)
rds_master_password = "ci-only-not-a-real-password"
