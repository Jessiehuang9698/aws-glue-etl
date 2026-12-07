# Independent personal DEV root. Never initialize it against the production state.
terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "expected_account_id" {
  type    = string
  default = "730335571595"
}

variable "aws_region" {
  type    = string
  default = "ca-central-1"
}

variable "data_bucket_name" {
  type    = string
  default = "dev-broker-730335571595-ca-central-1-an"
  validation {
    condition     = var.data_bucket_name == "dev-broker-730335571595-ca-central-1-an"
    error_message = "This personal DEV root may target only its designated DEV bucket."
  }
}

provider "aws" {
  region              = var.aws_region
  allowed_account_ids = [var.expected_account_id]
}

data "aws_caller_identity" "current" {
  lifecycle {
    postcondition {
      condition     = self.account_id == var.expected_account_id && startswith(self.arn, "arn:aws:sts::${var.expected_account_id}:assumed-role/${var.deployment_role_name}/")
      error_message = "Use the approved dev_broker_etl_deploy role in the expected AWS account, not root or PROD credentials."
    }
  }
}

resource "aws_s3_bucket" "lake" {
  bucket        = var.data_bucket_name
  tags          = local.tags
  force_destroy = false
  depends_on    = [data.aws_caller_identity.current]
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "lake" {
  bucket                  = aws_s3_bucket.lake.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "lake" {
  bucket = aws_s3_bucket.lake.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

locals {
  layers   = toset(["raw", "std", "cur"])
  prefixes = toset(["raw", "std", "cur", "quarantine", "config", "scripts", "athena_results"])
  bucket   = aws_s3_bucket.lake.arn
  scope    = "${var.aws_region}:${data.aws_caller_identity.current.account_id}"
  tags     = { Environment = "dev", Project = "broker-etl" }
}

resource "aws_s3_object" "marker" {
  for_each = var.atlas_only ? toset([]) : local.prefixes
  bucket   = aws_s3_bucket.lake.id
  key      = "${each.key}/"
  content  = ""
}

resource "aws_glue_catalog_database" "layer" {
  for_each   = var.atlas_only ? toset([]) : local.layers
  catalog_id = data.aws_caller_identity.current.account_id
  name       = "dev_broker_${each.key}_db"
  tags       = local.tags
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_athena_workgroup" "dev" {
  count         = var.atlas_only ? 0 : 1
  name          = "dev_broker_workgroup"
  force_destroy = false
  tags          = local.tags
  configuration {
    enforce_workgroup_configuration = true
    result_configuration {
      output_location       = "s3://${aws_s3_bucket.lake.bucket}/athena_results/"
      expected_bucket_owner = var.expected_account_id
      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }
}