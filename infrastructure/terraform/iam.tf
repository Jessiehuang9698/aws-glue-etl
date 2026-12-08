resource "aws_iam_role" "std_publish" {
  name = var.publisher_role_name
  tags = local.tags
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Action = "sts:AssumeRole", Principal = { AWS = data.aws_iam_role.runtime.arn }
  }] })
}

resource "aws_iam_role_policy" "std_publish" {
  name = "${local.resource_prefix}publish_validated_standardized_snapshot"
  role = aws_iam_role.std_publish.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = "s3:GetObject", Resource = [for d in values(local.datasets) : "${local.bucket_arn}/${trimsuffix(d.output.prefix, "/")}/_staging/compact/*"] },
    { Effect = "Allow", Action = "s3:PutObject", Resource = [for table in values(local.active_std_tables) : "${local.bucket_arn}/${table.published_prefix}current.parquet"] }
  ] })
}

resource "aws_iam_role_policy" "runtime" {
  name = "${local.resource_prefix}broker_runtime_access"
  role = data.aws_iam_role.runtime.name
  policy = templatefile("${path.module}/../iam/runtime-policy.json.tftpl", {
    account_id              = var.expected_account_id
    region                  = var.aws_region
    bucket_name             = local.bucket_name
    bucket_arn              = local.bucket_arn
    publisher_role_arn      = aws_iam_role.std_publish.arn
    crawler_workflow_name   = local.crawler_workflow_name
    raw_database_name       = var.glue_database_names.raw
    std_database_name       = var.glue_database_names.std
    job_arns                = jsonencode([for job in values(local.jobs) : "arn:aws:glue:${local.scope}:job/${job.name}"])
    crawler_arns            = jsonencode(concat([for name in values(local.raw_crawler_names) : "arn:aws:glue:${local.scope}:crawler/${name}"], [for name in values(local.std_crawler_names) : "arn:aws:glue:${local.scope}:crawler/${name}"]))
    raw_table_arns          = jsonencode([for d in values(local.csv_sources) : "arn:aws:glue:${local.scope}:table/${var.glue_database_names.raw}/${local.resource_prefix}${d.input.table}"])
    std_table_arns          = jsonencode(flatten([for table_name in keys(local.active_std_tables) : ["arn:aws:glue:${local.scope}:table/${var.glue_database_names.std}/${local.resource_prefix}${table_name}", "arn:aws:glue:${local.scope}:table/${var.glue_database_names.std}/${local.resource_prefix}${table_name}_*"]]))
    source_object_arns      = jsonencode([for d in values(local.datasets) : "${local.bucket_arn}/${d.source.prefix}*"])
    script_object_arns      = jsonencode(concat([for object in values(aws_s3_object.std_script) : object.arn], [aws_s3_object.raw_catalog_reader.arn, aws_s3_object.std_key_check.arn, aws_s3_object.std_dq_script.arn]))
    staging_object_arns     = jsonencode([for d in values(local.datasets) : "${local.bucket_arn}/${trimsuffix(d.output.prefix, "/")}/_staging/*"])
    published_object_arns   = jsonencode([for table in values(local.active_std_tables) : "${local.bucket_arn}/${table.published_prefix}*"])
    crawler_log_stream_arns = jsonencode(concat([for name in values(local.raw_crawler_names) : "arn:aws:logs:${local.scope}:log-group:/aws-glue/crawlers:log-stream:${name}*"], [for name in values(local.std_crawler_names) : "arn:aws:logs:${local.scope}:log-group:/aws-glue/crawlers:log-stream:${name}*"]))
  })
}

output "runtime_role_arn" { value = data.aws_iam_role.runtime.arn }