# Offline plan tests (Terraform CLI >= 1.7); no AWS credentials or calls.
mock_provider "aws" {
  mock_data "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::730335571595:role/dev_broker_etl_runtime" }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "730335571595"
      arn        = "arn:aws:sts::730335571595:assumed-role/dev_broker_etl_deploy/test"
    }
  }
}

run "dedicated_bucket_and_matching_keys" {
  command = plan
  assert {
    condition     = aws_s3_bucket.lake.bucket == "dev-broker-730335571595-ca-central-1-an" && toset([for m in aws_s3_object.marker : m.key]) == toset(["raw/", "std/", "cur/", "quarantine/", "config/", "scripts/", "athena_results/"])
    error_message = "DEV bucket or key layout differs from the approved architecture."
  }
  assert {
    condition     = one(one(aws_athena_workgroup.dev[0].configuration).result_configuration).output_location == "s3://dev-broker-730335571595-ca-central-1-an/athena_results/"
    error_message = "Athena results must stay in the DEV bucket."
  }
}

run "standard_csv_crawlers_only" {
  command = plan
  assert {
    condition     = toset(keys(aws_glue_crawler.raw_csv)) == toset(["beacon_brokerages", "brokertrack_access_export"]) && alltrue([for id, c in aws_glue_crawler.raw_csv : c.database_name == "dev_broker_raw_db" && c.table_prefix == "dev_raw_" && one(c.s3_target).path == "s3://dev-broker-730335571595-ca-central-1-an/raw/${id}/"])
    error_message = "Wrong crawler target, database or dataset selection."
  }
  assert {
    condition     = alltrue([for id, c in aws_glue_classifier.raw_csv : one(c.csv_classifier).custom_datatype_configured && length(one(c.csv_classifier).custom_datatypes) == length(local.csv_sources[id].data_quality.required_columns) && alltrue([for t in one(c.csv_classifier).custom_datatypes : t == "STRING"])])
    error_message = "Raw columns must be classified as strings."
  }
}

run "daily_toronto_and_routes" {
  command = plan
  assert {
    condition     = length(aws_scheduler_schedule.dataset) == 4 && alltrue([for id, s in aws_scheduler_schedule.dataset : s.state == "DISABLED" && s.schedule_expression == "cron(0 6 * * ? *)" && s.schedule_expression_timezone == "America/Toronto" && jsondecode(one(s.target).input).dataset == id])
    error_message = "Each dataset needs its own disabled daily Toronto schedule."
  }
  assert {
    condition     = alltrue([for id, d in local.datasets : local.workflow.States["Configure_${id}"].Next == (contains(keys(local.csv_sources), id) ? "PreviousCrawl" : "Standardize")]) && local.workflow.States.FreshCrawl.Choices[1].And[1].StringEqualsPath == "$.previous.Crawls[0].CrawlId" && local.workflow.States.FreshCrawl.Choices[1].Next == "WaitForCrawl" && local.workflow.States.CrawlOutcome.Default == "CrawlFailed"
    error_message = "Wrong crawler routing or stale crawl handling."
  }
  assert {
    condition     = local.workflow.States.Standardize.Next == "CheckSnapshot" && local.workflow.States.Standardize.Resource == "arn:aws:states:::glue:startJobRun.sync" && local.workflow.States.CheckSnapshot.Parameters.Arguments["--SNAPSHOT_ID.$"] == local.workflow.States.Standardize.Parameters.Arguments["--SNAPSHOT_ID.$"]
    error_message = "DQ must follow successful ETL and receive the same snapshot ID."
  }
}

run "manual_atlas_only" {
  command = plan
  variables { atlas_only = true }
  assert {
    condition     = toset(keys(aws_glue_job.pipeline)) == toset(["atlas_broker_master", "dq"]) && local.workflow.States.Configure_atlas_broker_master.Next == "Standardize" && !contains(keys(local.workflow.States), "StartCrawler")
    error_message = "The manual workflow must route only Atlas into ETL and snapshot DQ."
  }
  assert {
    condition     = length(aws_scheduler_schedule_group.dev) + length(aws_glue_classifier.raw_csv) + length(aws_glue_crawler.raw_csv) + length(aws_iam_role_policy.dev) + length(aws_athena_workgroup.dev) + length(aws_glue_catalog_database.layer) == 0
    error_message = "The Atlas smoke test must not provision unrelated infrastructure."
  }
}

run "reject_prod_bucket_override" {
  command = plan
  variables {
    data_bucket_name = "broker-730335571595-ca-central-1-an"
  }
  expect_failures = [var.data_bucket_name]
}

run "reject_prod_role_inputs" {
  command = plan
  variables {
    runtime_role_name    = "broker_etl_runtime"
    deployment_role_name = "broker_etl_deploy"
  }
  expect_failures = [var.runtime_role_name, var.deployment_role_name]
}

run "reject_root" {
  command = plan
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "730335571595"
      arn        = "arn:aws:iam::730335571595:root"
    }
  }
  expect_failures = [data.aws_caller_identity.current]
}