data "aws_caller_identity" "current" {
  lifecycle {
    postcondition {
      condition     = self.account_id == var.expected_account_id && startswith(self.arn, "arn:aws:sts::${var.expected_account_id}:assumed-role/${var.deployment_role_name}/")
      error_message = "Use the configured environment deployment role in the expected AWS account."
    }
  }
}

data "aws_s3_bucket" "lake" {
  count  = var.manage_data_bucket ? 0 : 1
  bucket = var.data_bucket_name

  lifecycle {
    postcondition {
      condition     = self.bucket_region == var.aws_region
      error_message = "The existing data bucket is not in the configured platform region."
    }
  }
}

data "aws_iam_role" "runtime" {
  name = var.runtime_role_name
}