# GitHub Actions authenticates using OIDC before invoking Terraform.
provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.expected_account_id]
}
