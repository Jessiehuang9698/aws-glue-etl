locals {
  resource_prefix = var.environment == "dev" ? "dev_" : ""
  scope           = "${var.aws_region}:${data.aws_caller_identity.current.account_id}"
  tags            = { Environment = var.environment, Project = "broker-etl" }
  layers          = toset(["raw", "std", "cur"])
  prefixes        = toset(["raw", "std", "cur", "quarantine", "config", "scripts", "athena_results"])
  bucket_name     = var.data_bucket_name
  bucket_arn      = var.manage_data_bucket ? aws_s3_bucket.lake[0].arn : data.aws_s3_bucket.lake[0].arn
  scripts_uri     = "s3://${local.bucket_name}/${trimsuffix(var.scripts_prefix, "/")}"
  datasets        = yamldecode(file("${path.module}/../../config/datasets.yaml")).datasets
  tables          = yamldecode(file("${path.module}/../../config/std_tables.yaml")).tables

  workflow_name         = "${local.resource_prefix}broker_etl_workflow"
  crawler_workflow_name = "${local.resource_prefix}broker_crawler_runner"
  dq_name               = "${local.resource_prefix}dq_std_snapshot"
}