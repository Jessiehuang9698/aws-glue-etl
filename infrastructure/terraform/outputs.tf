output "account_id" {
  description = "Verified AWS account ID from the active credentials."
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "Configured platform region."
  value       = var.aws_region
}

output "data_bucket_name" {
  description = "Name returned by the data lake bucket lookup."
  value       = data.aws_s3_bucket.lake.id
}

output "data_bucket_arn" {
  description = "ARN returned by the data lake bucket lookup."
  value       = data.aws_s3_bucket.lake.arn
}

output "lake_uris" {
  description = "S3 locations of the five top-level lake prefixes."
  value       = local.lake_uris
}

output "glue_database_names" {
  description = "Names of the managed Glue catalog databases by layer."
  value       = { for layer, database in aws_glue_catalog_database.layer : layer => database.name }
}