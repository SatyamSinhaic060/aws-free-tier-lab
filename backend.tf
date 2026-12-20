# ==============================================================================
# Remote State Backend (S3 + Native S3 State Locking) — COMMENTED OUT BY DEFAULT
# ==============================================================================
# Terraform 1.11+ supports native S3 lockfiles (`use_lockfile = true`), so you
# do NOT need a DynamoDB table for state locking.
#
# By default, Terraform keeps state locally in `terraform.tfstate` (gitignored).
# When you are ready to move state to S3, run this ONE-TIME bootstrap manually
# in WSL (replace <UNIQUE-BUCKET-NAME> and <REGION> first):
#
#   aws s3api create-bucket \
#     --bucket <UNIQUE-BUCKET-NAME> \
#     --region <REGION> \
#     --create-bucket-configuration LocationConstraint=<REGION>
#
#   aws s3api put-bucket-versioning \
#     --bucket <UNIQUE-BUCKET-NAME> \
#     --versioning-configuration Status=Enabled
#
#   aws s3api put-bucket-encryption \
#     --bucket <UNIQUE-BUCKET-NAME> \
#     --server-side-encryption-configuration \
#     '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
#
#   aws s3api put-public-access-block \
#     --bucket <UNIQUE-BUCKET-NAME> \
#     --public-access-block-configuration \
#     BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
#
# Then uncomment the block below, update `bucket` and `region`, and run:
#   terraform init -migrate-state
# ==============================================================================

# terraform {
#   backend "s3" {
#     bucket       = "CHANGE-ME-unique-tfstate-bucket-name"
#     key          = "aws-free-tier-lab/terraform.tfstate"
#     region       = "ap-southeast-2"
#     encrypt      = true
#     use_lockfile = true
#   }
# }
