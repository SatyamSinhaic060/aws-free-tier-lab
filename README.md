# AWS Free Plan (2026) Hardened Terraform Security Lab

A modular, zero-trust Terraform lab built for the **2026 AWS Builder ID Free Plan** (Always Free monthly services + up to `$200` credits). Every credit-consuming service defaults to `false` in `terraform.tfvars` so Layer 1 stays near `$0/mo` while Layer 2 labs toggle on strictly when needed.

## Architecture

- **Layer 1 — Always-Free Core (`true` by default):** `core_security`, `networking`, `serverless_bus`, `devops_edge`
- **Layer 2 — On-Demand Credit Labs (`false` by default):** `ec2_ssm`, `nat_alb` (split `enable_nat` / `enable_alb` flags), `eks_lab`, `data_ai_lab` (individual sub-flags)
- **Layer 3 — DevSecOps & Docs:** `.github/workflows/terraform-sec.yml`, `.github/ci-scan.tfvars`, `.trivyignore`, `docs/SERVICE_MAP.md`

See [docs/SERVICE_MAP.md](docs/SERVICE_MAP.md) for the complete service, quota, cost, and exclusion matrix.

## Prerequisites (WSL / Ubuntu)

- `terraform` `>= 1.11` (native S3 `use_lockfile = true` and `ephemeral` / `password_wo`)
- `aws` CLI `>= 2.32.0` (supports `aws login --remote`)
- `session-manager-plugin` (for zero-SSH EC2 access)
- `checkov` and `trivy` CLI
- *Optional:* `tflint` — follow the official release installation instructions on GitHub (`terraform-linters/tflint`) and run `tflint --init` in the repo root.

## 1. Zero-Key Authentication (`aws login --remote`)

Never create long-lived IAM access keys (`AKIA...`). **Do NOT enable AWS Organizations or IAM Identity Center (SSO)** on a Free Plan account — doing so upgrades it to a Paid Plan and forfeits remaining credits.

1. In the AWS IAM Console, create an IAM user (e.g., `tf-builder`) with **MFA enabled**.
2. Attach project permissions plus the AWS managed policy **`SignInLocalDevelopmentAccess`**.
3. Log in from WSL:
   ```bash
   aws login --remote
   aws sts get-caller-identity
   ```
   Confirm the returned ARN shows `user/tf-builder`, **not** `:root`.

## 2. Local Configuration & Important Gotchas

```bash
cp terraform.tfvars.example terraform.tfvars
```

Before deploying, check these settings in your gitignored `terraform.tfvars`:

- **Brand-new AWS account? Set `create_ssm_instance_profile = true`:** By default this repo reuses an existing IAM instance profile named `"Terraform"` (carried over from `semgrep-lab`). If your Builder ID account does not have that profile yet, set `create_ssm_instance_profile = true`.
- **Region switching:** Defaults to `ap-southeast-2` (Sydney). Change `aws_region = "ap-south-1"` (Mumbai) in `terraform.tfvars` if desired.
- **RDS password safety (`enable_rds = true`):** `rds_master_password` is marked `ephemeral = true`, so it never enters `terraform.tfstate`. Do **not** save real passwords inside `terraform.tfvars` — pass it only in your active shell:
  ```bash
  export TF_VAR_rds_master_password="your-strong-temporary-password"
  ```
- **Bedrock model availability:** Before invoking `amazon.nova-micro-v1:0` (or another model), verify it is enabled and available in your chosen region (`ap-southeast-2` vs `ap-south-1`) or substitute a regional cross-region inference profile ARN.
- **Ubuntu 24.04 `apt` tip (`ec2_ssm`):** `aws ssm start-session` works over TCP `443`, but Ubuntu 24.04's default EC2 mirror uses plain HTTP (port `80`). If `apt update` hangs under TCP `443`-only egress, update `/etc/apt/sources.list.d/ubuntu.sources` to `https://` (or temporarily permit outbound port `80` while installing packages).

## 3. Safe Deploy & Toggle Workflow

```bash
# Always review plans first
terraform init
terraform plan
terraform apply                                # Layer 1 Always-Free core only

# Toggle ONE Layer 2 lab on at a time:
terraform apply -var="enable_ec2_ssm=true"
aws ssm start-session --target <instance-id> --region <aws-region>
terraform apply -var="enable_ec2_ssm=false"    # Tear down immediately when finished

# EKS requires NAT for private-subnet worker nodes (ALB stays off):
terraform apply -var="enable_nat=true" -var="enable_eks=true"
aws eks update-kubeconfig --region <aws-region> --name <cluster-name>
terraform apply -var="enable_eks=false" -var="enable_nat=false"
```

## 4. Local Security Scans (Same Checks as CI)

```bash
terraform fmt -check -recursive
terraform validate
checkov -d . --framework terraform --skip-download --quiet --compact
trivy config --skip-dirs .terraform --skip-check-update --ignorefile .trivyignore .
trivy config --skip-dirs .terraform --skip-check-update --ignorefile .trivyignore --tf-vars .github/ci-scan.tfvars .
```

## 5. Full Teardown Checklist

1. Toggle every Layer 2 flag back to `false` and run `terraform apply`.
2. Run `terraform plan` and verify zero running EC2, NAT Gateway, ALB, EKS, RDS, ElastiCache, or Route 53 Hosted Zone resources remain.
3. For a complete wipe of Layer 1, either empty the CloudTrail/Edge S3 buckets in the console or temporarily set `cloudtrail_force_destroy = true` and `edge_s3_force_destroy = true`, then run `terraform destroy`.
4. If you bootstrapped the optional S3 remote-state bucket from `backend.tf`, empty and delete it separately.
5. Check the **AWS Billing & Cost Management Console** after 24 hours to verify zero unexpected credit burn.
