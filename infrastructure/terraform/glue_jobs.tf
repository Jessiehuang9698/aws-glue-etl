# Define jobs independently of scheduling: datasets.yaml's enabled flag is for
# orchestration. Nothing in this file starts or schedules a job.

locals {
  std_datasets = yamldecode(file("${path.module}/../../config/datasets.yaml")).datasets
  std_tables   = yamldecode(file("${path.module}/../../config/std_tables.yaml")).tables
  std_job_defaults = {
    glue_version        = "5.0"
    worker_type         = "G.1X"
    number_of_workers   = 2
    timeout             = 60
    queuing_enabled     = true
    max_concurrent_runs = 1
    # Used only when queuing is disabled. Glue does not support both.
    max_retries = 1
  }
  std_settings = {
    for id, dataset in local.std_datasets : id => merge(local.std_job_defaults, try(dataset.pipeline.job_overrides, {}))
  }
  std_scripts = {
    for id, dataset in local.std_datasets : id => "${path.module}/../../glue/jobs/standardized/${dataset.pipeline.etl_job}.py"
  }
}

resource "aws_s3_object" "std_script" {
  for_each    = local.std_scripts
  bucket      = data.aws_s3_bucket.lake.id
  key         = "artifacts/glue/standardized/${basename(each.value)}"
  source      = each.value
  source_hash = filemd5(each.value)
}

resource "aws_s3_object" "std_key_check" {
  bucket      = data.aws_s3_bucket.lake.id
  key         = "artifacts/glue/framework/std_key_check.py"
  source      = "${path.module}/../../glue/framework/std_key_check.py"
  source_hash = filemd5("${path.module}/../../glue/framework/std_key_check.py")
}

resource "aws_glue_job" "standardized" {
  for_each                = local.std_datasets
  name                    = each.value.pipeline.etl_job
  role_arn                = data.aws_iam_role.runtime.arn
  depends_on              = [aws_iam_role_policy.runtime]
  glue_version            = local.std_settings[each.key].glue_version
  worker_type             = local.std_settings[each.key].worker_type
  number_of_workers       = local.std_settings[each.key].number_of_workers
  timeout                 = local.std_settings[each.key].timeout
  job_run_queuing_enabled = local.std_settings[each.key].queuing_enabled
  max_retries             = local.std_settings[each.key].queuing_enabled ? null : local.std_settings[each.key].max_retries

  command {
    name            = "glueetl"
    script_location = "s3://${data.aws_s3_bucket.lake.id}/${aws_s3_object.std_script[each.key].key}"
  }

  execution_property {
    max_concurrent_runs = local.std_settings[each.key].max_concurrent_runs
  }

  default_arguments = {
    "--LAKE_BUCKET" = data.aws_s3_bucket.lake.id
    "--SOURCE_KEY"  = "${each.value.source.prefix}${each.value.source.file_name}"
    "--STD_PREFIX"  = each.value.output.prefix
  }

  lifecycle {
    precondition {
      condition     = length(setsubtract(keys(try(each.value.pipeline.job_overrides, {})), keys(local.std_job_defaults))) == 0
      error_message = "Unknown pipeline.job_overrides key; use a setting defined in std_job_defaults."
    }
    precondition {
      condition     = !local.std_settings[each.key].queuing_enabled || try(each.value.pipeline.job_overrides.max_retries, 0) == 0
      error_message = "Disable queuing before requesting native Glue retries."
    }
  }
}