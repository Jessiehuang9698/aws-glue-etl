locals {
  dq_job_name = "dq_std_snapshot"
  dq_script   = "${path.module}/../../glue/jobs/quality/check_std_snapshot.py"
  dq_rules = { for d in values(local.std_datasets) : d.output.table => {
    prefix     = d.output.prefix
    unique_key = local.std_tables[d.output.table].unique_key
  } }
}

resource "aws_s3_object" "std_quality_script" {
  bucket      = data.aws_s3_bucket.lake.id
  key         = "artifacts/glue/quality/check_std_snapshot.py"
  source      = local.dq_script
  source_hash = filemd5(local.dq_script)
}

resource "aws_glue_job" "std_quality" {
  name                    = local.dq_job_name
  role_arn                = data.aws_iam_role.runtime.arn
  depends_on              = [aws_iam_role_policy.runtime]
  glue_version            = local.std_job_defaults.glue_version
  worker_type             = local.std_job_defaults.worker_type
  number_of_workers       = local.std_job_defaults.number_of_workers
  timeout                 = local.std_job_defaults.timeout
  job_run_queuing_enabled = local.std_job_defaults.queuing_enabled
  execution_property {
    max_concurrent_runs = local.std_job_defaults.max_concurrent_runs
  }
  command {
    name            = "glueetl"
    script_location = "s3://${data.aws_s3_bucket.lake.id}/${aws_s3_object.std_quality_script.key}"
  }
  non_overridable_arguments = {
    "--STD_RULES"      = jsonencode(local.dq_rules)
    "--LAKE_BUCKET"    = data.aws_s3_bucket.lake.id
    "--extra-py-files" = "s3://${data.aws_s3_bucket.lake.id}/${aws_s3_object.std_key_check.key}"
  }
}

# No automatic schedule. Only enabled datasets get a runnable two-stage workflow.
resource "aws_sfn_state_machine" "std_then_quality" {
  for_each = { for k, d in local.std_datasets : k => d if d.enabled }
  name     = "broker-${each.key}-std-dq"
  role_arn = data.aws_iam_role.runtime.arn
  type     = "STANDARD"
  definition = jsonencode({
    StartAt = "NewSnapshot"
    States = {
      NewSnapshot = { Type = "Pass", Parameters = { "id.$" = "States.UUID()" }, Next = "Standardize" }
      Standardize = {
        Type       = "Task", Resource = "arn:aws:states:::glue:startJobRun.sync"
        Parameters = { JobName = aws_glue_job.standardized[each.key].name, Arguments = { "--SNAPSHOT_ID.$" = "$.id" } }
        ResultPath = null, Next = "CheckSnapshot"
      }
      CheckSnapshot = {
        Type       = "Task", Resource = "arn:aws:states:::glue:startJobRun.sync"
        Parameters = { JobName = aws_glue_job.std_quality.name, Arguments = { "--STD_TABLE" = each.value.output.table, "--SNAPSHOT_ID.$" = "$.id" } }
        End        = true
      }
    }
  })
}