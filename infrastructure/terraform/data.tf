data "aws_caller_identity" "current" {
  lifecycle {
    postcondition {
      condition     = self.account_id == var.expected_account_id && startswith(self.arn, "arn:aws:sts::${var.expected_account_id}:assumed-role/${var.deployment_role_name}/")
      error_message = "Expected the approved production deployment-role session in the configured account."
    }
  }
}

data "aws_s3_bucket" "lake" {
  bucket = var.data_bucket_name

  lifecycle {
    postcondition {
      condition     = self.bucket_region == var.aws_region
      error_message = "The existing data bucket is not in the configured platform region."
    }
  }
}