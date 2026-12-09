terraform {
  # Supply backend-dev.hcl or backend-prod.hcl explicitly during init.
  backend "s3" {}
}