# TFLint configuration (used in GitHub Actions CI and optional local runs).
# Note: `tflint` is not installed locally yet; see README.md for optional WSL install steps.

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
