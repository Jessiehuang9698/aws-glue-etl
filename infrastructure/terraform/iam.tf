locals {
  account_region = "${var.aws_region}:${data.aws_caller_identity.current.account_id}"
  glue_base      = "arn:aws:glue:${local.account_region}"
  lake_arn       = data.aws_s3_bucket.lake.arn
  raw_datasets   = { for k, d in local.std_datasets : k => d if d.pipeline.scenario == "standard" }
  runtime_reads  = concat([for d in values(local.std_datasets) : "${d.source.prefix}*"], [for path in values(local.std_scripts) : "artifacts/glue/standardized/${basename(path)}"], ["config/datasets.yaml", aws_s3_object.std_key_check.key, aws_s3_object.std_quality_script.key])
  # Wildcards cover run-specific Parquet parts and Spark temporary commit files only.
  stage_paths = [for d in values(local.std_datasets) : "${d.output.prefix}_staging/*"]
  catalog_targets = concat(["${local.glue_base}:catalog"],
    [for layer in ["raw", "std"] : "${local.glue_base}:database/${var.glue_database_names[layer]}"],
    [for d in values(local.raw_datasets) : "${local.glue_base}:table/${var.glue_database_names.raw}/${d.input.table}"],
  [for d in values(local.std_datasets) : "${local.glue_base}:table/${var.glue_database_names.std}/${d.output.table}"])
}

resource "aws_iam_role_policy" "runtime" {
  name = "platform-runtime"
  role = data.aws_iam_role.runtime.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "BucketMetadata", Effect = "Allow", Action = "s3:GetBucketLocation", Resource = local.lake_arn },
      { Sid = "ListPlatformPrefixes", Effect = "Allow", Action = "s3:ListBucket", Resource = local.lake_arn,
        Condition = { StringLike = { "s3:prefix" = concat(local.runtime_reads, local.stage_paths,
          [for d in values(local.std_datasets) : trimsuffix(d.source.prefix, "/")],
      [for d in values(local.std_datasets) : "${d.output.prefix}_staging"]) } } },
      { Sid = "ReadInputsAndCode", Effect = "Allow", Action = "s3:GetObject", Resource = [for p in local.runtime_reads : "${local.lake_arn}/${p}"] },
      { Sid = "StageSparkOutput", Effect = "Allow", Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"], Resource = [for p in local.stage_paths : "${local.lake_arn}/${p}"] },
      { Sid = "CatalogMetadata", Effect = "Allow", Action = ["glue:GetDatabase", "glue:GetTable", "glue:GetTables", "glue:CreateTable", "glue:UpdateTable", "glue:GetPartition", "glue:GetPartitions", "glue:BatchGetPartition", "glue:CreatePartition", "glue:BatchCreatePartition", "glue:UpdatePartition"], Resource = local.catalog_targets },
      { Sid = "RunStandardizedJobs", Effect = "Allow", Action = ["glue:StartJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:BatchStopJobRun"], Resource = concat([for d in values(local.std_datasets) : "${local.glue_base}:job/${d.pipeline.etl_job}"], ["${local.glue_base}:job/${local.dq_job_name}"]) },
      { Sid = "RunRawCrawlers", Effect = "Allow", Action = ["glue:StartCrawler", "glue:GetCrawler"], Resource = [for d in values(local.raw_datasets) : "${local.glue_base}:crawler/${d.pipeline.raw_crawler}"] },
      # Glue creates log streams dynamically per run under these service log groups.
      { Sid = "GlueLogs", Effect = "Allow", Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], Resource = ["arn:aws:logs:${local.account_region}:log-group:/aws-glue/jobs/*", "arn:aws:logs:${local.account_region}:log-group:/aws-glue/crawlers", "arn:aws:logs:${local.account_region}:log-group:/aws-glue/crawlers:*"] }
    ]
  })
}

output "runtime_role_arn" {
  description = "Execution role for platform Glue jobs, crawlers and broker-* workflows."
  value       = data.aws_iam_role.runtime.arn
}