# Terraform CLI and provider version constraints.
# Upgraded from semgrep-lab baseline (>= 1.5.0, hashicorp/aws ~> 5.0).

terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.8"
    }
  }
}
