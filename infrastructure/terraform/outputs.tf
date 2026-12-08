output "account_id" {
  description = "Verified AWS account ID from the active credentials."
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "Configured platform region."
  value       = var.aws_region
}

output "data_bucket_name" {
  value = local.bucket_name
}

output "data_bucket_arn" {
  value = local.bucket_arn
}

output "glue_database_names" {
  description = "Names of the managed Glue catalog databases by layer."
  value       = { for layer, database in aws_glue_catalog_database.layer : layer => database.name }
}