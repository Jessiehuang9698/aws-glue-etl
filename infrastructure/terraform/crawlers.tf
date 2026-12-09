locals {
  raw_crawler_names = var.raw_crawler_names
  active_std_tables = {
    for table_name, table in local.tables : table_name => table
    if contains([for dataset in values(local.datasets) : dataset.output.table], table_name)
  }
  std_crawler_names = {
    for table_name, table in local.active_std_tables : table_name => "${local.resource_prefix}std_${table.crawler_id}_crawler"
  }
}

resource "aws_glue_classifier" "raw_csv" {
  for_each = local.csv_sources
  name     = "${local.resource_prefix}${each.key}_csv"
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
  database_name = var.glue_database_names.raw
  role          = data.aws_iam_role.runtime.arn
  classifiers   = [aws_glue_classifier.raw_csv[each.key].name]
  table_prefix  = "${local.resource_prefix}raw_"
  tags          = local.tags
  s3_target { path = "s3://${local.bucket_name}/${each.value.source.prefix}" }
  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }
}

resource "aws_glue_crawler" "std" {
  for_each      = local.active_std_tables
  name          = local.std_crawler_names[each.key]
  role          = data.aws_iam_role.runtime.arn
  database_name = var.glue_database_names.std
  table_prefix  = "${local.resource_prefix}std_"
  tags          = local.tags
  s3_target { path = "s3://${local.bucket_name}/${each.value.published_prefix}" }
  schema_change_policy {
    delete_behavior = "LOG"
    update_behavior = "UPDATE_IN_DATABASE"
  }
}