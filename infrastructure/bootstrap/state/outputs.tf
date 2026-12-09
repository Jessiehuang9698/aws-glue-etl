output "state_bucket_name" {
  description = "Dedicated bucket for the DEV and PROD Terraform state keys."
  value       = aws_s3_bucket.state.bucket
}

output "state_bucket_arn" {
  description = "Bucket ARN for scoping separately administered backend permissions."
  value       = aws_s3_bucket.state.arn
}