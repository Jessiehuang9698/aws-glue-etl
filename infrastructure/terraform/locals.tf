locals {
  lake_uris = {
    for prefix in ["raw", "std", "cur", "quarantine", "config"] :
    prefix => "s3://${data.aws_s3_bucket.lake.id}/${prefix}/"
  }

  table_prefixes   = { for layer in keys(var.glue_database_names) : layer => "${layer}_" }
  crawler_prefixes = { for layer in keys(var.glue_database_names) : layer => "crawler_${layer}_" }
  job_prefixes     = { for layer in ["std", "cur"] : layer => local.table_prefixes[layer] }
  dq_prefix        = "dq_"
}