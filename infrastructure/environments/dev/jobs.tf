variable "atlas_only" {
  description = "Provision only the manual Atlas ETL and DQ workflow on the existing DEV lake and runtime role."
  type        = bool
  default     = false
}

locals {
  datasets = { for id, dataset in yamldecode(file("${path.module}/../../../config/datasets.yaml")).datasets : id => dataset if !var.atlas_only || id == "atlas_broker_master" }
  tables   = yamldecode(file("${path.module}/../../../config/std_tables.yaml")).tables
  dq_name  = "dev_dq_std_snapshot"
  scripts  = "s3://${aws_s3_bucket.lake.bucket}/scripts"
  jobs = merge({ for id, d in local.datasets : id => {
    name = "dev_${d.pipeline.etl_job}"
    path = "standardized/${d.pipeline.etl_job}.py"
    args = merge({ "--SOURCE_KEY" = "${d.source.prefix}${d.source.file_name}", "--STD_PREFIX" = d.output.prefix }, try(local.catalog_args[id], {}))
    } }, { dq = {
    name = local.dq_name
    path = "quality/check_std_snapshot.py"
    args = {
      "--extra-py-files" = "${local.scripts}/framework/std_key_check.py"
      "--STD_RULES" = jsonencode({ for d in values(local.datasets) : d.output.table => {
        prefix = d.output.prefix, unique_key = local.tables[d.output.table].unique_key
      } })
    }
  } })
}

resource "aws_glue_job" "pipeline" {
  for_each                = local.jobs
  name                    = each.value.name
  role_arn                = data.aws_iam_role.runtime.arn
  glue_version            = "5.0"
  worker_type             = "G.1X"
  number_of_workers       = 2
  timeout                 = 60
  job_run_queuing_enabled = true
  tags                    = local.tags
  execution_property { max_concurrent_runs = 1 }
  command {
    name            = "glueetl"
    script_location = "${local.scripts}/${each.value.path}"
  }
  non_overridable_arguments = merge(each.value.args, {
    "--LAKE_BUCKET"            = aws_s3_bucket.lake.bucket
    "--TempDir"                = "s3://${aws_s3_bucket.lake.bucket}/std/_scratch/_staging/${each.key}/"
    "--custom-logGroup-prefix" = "dev_broker_glue"
  })
}