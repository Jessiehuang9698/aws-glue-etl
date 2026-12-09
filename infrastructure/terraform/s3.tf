resource "aws_s3_object" "marker" {
  for_each = local.prefixes
  bucket   = local.bucket_name
  key      = "${each.key}/"
  content  = ""
}

resource "aws_athena_workgroup" "environment" {
  name          = var.athena_workgroup_name
  force_destroy = false
  tags          = local.tags
  configuration {
    enforce_workgroup_configuration = true
    result_configuration {
      output_location       = "s3://${local.bucket_name}/athena_results/"
      expected_bucket_owner = var.expected_account_id
      encryption_configuration { encryption_option = "SSE_S3" }
    }
  }
}