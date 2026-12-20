# Primary AWS provider using your chosen region (default: ap-southeast-2).
# To switch to Mumbai, set aws_region = "ap-south-1" in your local terraform.tfvars.
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# Secondary AWS provider pinned to us-east-1.
# Required for global services such as Amazon ECR Public (aws_ecrpublic_repository).
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
