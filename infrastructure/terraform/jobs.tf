locals {
  csv_sources = { for id, d in local.datasets : id => d if d.pipeline.scenario == "standard" }
  catalog_args = { for id, d in local.csv_sources : id => {
    "--RAW_DATABASE"   = var.glue_database_names.raw
    "--RAW_TABLE"      = "${local.resource_prefix}${d.input.table}"
    "--RAW_COLUMNS"    = jsonencode(d.data_quality.required_columns)
    "--extra-py-files" = "${local.scripts_uri}/framework/raw_catalog_reader.py"
  } }
  jobs = merge({ for id, d in local.datasets : id => {
    name = "${local.resource_prefix}${d.pipeline.etl_job}"
    path = "standardized/${d.pipeline.etl_job}.py"
    args = merge({
      "--SOURCE_KEY" = "${d.source.prefix}${d.source.file_name}"
      "--STD_PREFIX" = d.output.prefix
    }, try(local.catalog_args[id], {}))
    } }, { dq = {
    name = local.dq_name
    path = "quality/check_std_snapshot.py"
    args = {
      "--STD_PUBLISH_ROLE" = aws_iam_role.std_publish.arn
      "--extra-py-files"   = "${local.scripts_uri}/framework/std_key_check.py"
      "--STD_RULES" = jsonencode({ for d in values(local.datasets) : d.output.table => {
        prefix           = d.output.prefix
        published_prefix = local.tables[d.output.table].published_prefix
        unique_key       = local.tables[d.output.table].unique_key
      } })
    }
  } })
}

resource "aws_s3_object" "std_script" {
  for_each    = local.datasets
  bucket      = local.bucket_name
  key         = "${var.scripts_prefix}/standardized/${each.value.pipeline.etl_job}.py"
  source      = "${path.module}/../../glue/jobs/standardized/${each.value.pipeline.etl_job}.py"
  source_hash = filemd5("${path.module}/../../glue/jobs/standardized/${each.value.pipeline.etl_job}.py")
}

resource "aws_s3_object" "raw_catalog_reader" {
  bucket      = local.bucket_name
  key         = "${var.scripts_prefix}/framework/raw_catalog_reader.py"
  source      = "${path.module}/../../glue/framework/raw_catalog_reader.py"
  source_hash = filemd5("${path.module}/../../glue/framework/raw_catalog_reader.py")
}

resource "aws_s3_object" "std_key_check" {
  bucket      = local.bucket_name
  key         = "${var.scripts_prefix}/framework/std_key_check.py"
  source      = "${path.module}/../../glue/framework/std_key_check.py"
  source_hash = filemd5("${path.module}/../../glue/framework/std_key_check.py")
}

resource "aws_s3_object" "std_dq_script" {
  bucket      = local.bucket_name
  key         = "${var.scripts_prefix}/quality/check_std_snapshot.py"
  source      = "${path.module}/../../glue/jobs/quality/check_std_snapshot.py"
  source_hash = filemd5("${path.module}/../../glue/jobs/quality/check_std_snapshot.py")
  lifecycle {
    create_before_destroy = true
  }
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
    script_location = each.key == "dq" ? "s3://${local.bucket_name}/${aws_s3_object.std_dq_script.key}" : "s3://${local.bucket_name}/${aws_s3_object.std_script[each.key].key}"
  }
  non_overridable_arguments = merge(each.value.args, {
    "--LAKE_BUCKET"            = local.bucket_name
    "--TempDir"                = "s3://${local.bucket_name}/std/_scratch/_staging/${each.key}/"
    "--custom-logGroup-prefix" = "${local.resource_prefix}broker_glue"
  })
}