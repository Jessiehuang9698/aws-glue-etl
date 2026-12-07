locals {
  raw_crawler_names = {
    beacon_brokerages         = "dev_raw_beacon_crawler"
    brokertrack_access_export = "dev_raw_brokertrack_crawler"
  }
  csv_sources = { for id, d in yamldecode(file("${path.module}/../../../config/datasets.yaml")).datasets : id => d if d.pipeline.scenario == "standard" }
}

resource "aws_glue_classifier" "raw_csv" {
  for_each = local.csv_sources
  name     = "dev_${each.key}_csv"
  csv_classifier {
    contains_header            = "PRESENT"
    delimiter                  = each.value.source.delimiter
    quote_symbol               = "\""
    header                     = [for c in each.value.data_quality.required_columns : lower(c)]
    custom_datatype_configured = true
    custom_datatypes           = [for c in each.value.data_quality.required_columns : "STRING"]
    serde                      = "OpenCSVSerDe"
  }
}

resource "aws_glue_crawler" "raw_csv" {
  for_each      = local.csv_sources
  name          = local.raw_crawler_names[each.key]
  database_name = aws_glue_catalog_database.layer["raw"].name
  role          = data.aws_iam_role.runtime.arn
  classifiers   = [aws_glue_classifier.raw_csv[each.key].name]
  table_prefix  = "dev_raw_"
  depends_on    = [aws_iam_role_policy.dev]
  tags          = local.tags
  s3_target {
    path = "s3://${aws_s3_bucket.lake.bucket}/${each.value.source.prefix}"
  }
  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }
  lifecycle {
    precondition {
      condition     = each.value.source.prefix == "raw/${each.key}/" && each.value.source.format == "csv"
      error_message = "Raw crawlers require a dataset-specific raw/<dataset>/ CSV target."
    }
  }
}

# Feed these to the two DEV job definitions when provisioning compute. The
# framework helper is application code: upload it alongside the ETL scripts.
locals {
  catalog_args = { for id, d in local.csv_sources : id => {
    "--LAKE_BUCKET"    = aws_s3_bucket.lake.bucket
    "--SOURCE_KEY"     = "${d.source.prefix}${d.source.file_name}"
    "--STD_PREFIX"     = d.output.prefix
    "--RAW_DATABASE"   = aws_glue_catalog_database.layer["raw"].name
    "--RAW_TABLE"      = "dev_${d.input.table}"
    "--RAW_COLUMNS"    = jsonencode(d.data_quality.required_columns)
    "--extra-py-files" = "s3://${aws_s3_bucket.lake.bucket}/scripts/framework/raw_catalog_reader.py"
  } }
}

output "raw_catalog_job_arguments" { value = local.catalog_args }