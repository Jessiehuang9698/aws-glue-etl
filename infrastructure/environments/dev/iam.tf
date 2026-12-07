locals {
  roles = {
    runtime = {
      name   = var.runtime_role_name
      reads  = ["config/*", "scripts/*", "raw/*", "std/*/_staging/*"]
      writes = ["std/*/_staging/*", "quarantine/*"]
      layer  = "raw"
    }
    publisher = {
      name   = "dev_broker_publisher"
      reads  = ["scripts/publisher/*", "std/*/_staging/*", "std/*/versions/*"]
      writes = ["std/*/versions/*"]
      layer  = "std"
    }
  }
  glue_trust = { Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "glue.amazonaws.com" } }
}

resource "aws_iam_role" "dev" {
  for_each           = { for k, role in local.roles : k => role if !var.atlas_only && k == "publisher" }
  name               = each.value.name
  tags               = local.tags
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [local.glue_trust] })
}

resource "aws_iam_role_policy" "dev" {
  for_each = { for k, role in local.roles : k => role if !var.atlas_only }
  name     = "dev_broker_${each.key}_access"
  role     = each.key == "runtime" ? data.aws_iam_role.runtime.name : aws_iam_role.dev[each.key].id
  policy = jsonencode({ Version = "2012-10-17", Statement = concat([
    { Sid = "LocateLake", Effect = "Allow", Action = "s3:GetBucketLocation", Resource = local.bucket },
    { Sid = "ListDevPaths", Effect = "Allow", Action = "s3:ListBucket", Resource = local.bucket,
      Condition = { StringLike = { "s3:prefix" = distinct(concat(each.value.reads, each.value.writes,
    [for p in concat(each.value.reads, each.value.writes) : trimsuffix(p, "/*")])) } } },
    { Sid = "ReadDevObjects", Effect = "Allow", Action = "s3:GetObject", Resource = [for p in each.value.reads : "${local.bucket}/${p}"] },
    { Sid = "WriteDevObjects", Effect = "Allow", Action = ["s3:PutObject", "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts"], Resource = [for p in each.value.writes : "${local.bucket}/${p}"] },
    # Deny object mutations outside the role's DEV write paths, even if another identity policy grants them.
    { Sid = "GuardWriteBoundary", Effect = "Deny", Action = ["s3:PutObject*", "s3:DeleteObject*", "s3:AbortMultipartUpload"], NotResource = [for p in each.value.writes : "${local.bucket}/${p}"] },
    # Catalog operations need catalog, database and table ancestors. No PROD DB or table ARNs.
    { Sid = "ManageDevTableMetadata", Effect = "Allow", Action = ["glue:GetDatabase", "glue:GetTable", "glue:GetTables", "glue:CreateTable", "glue:UpdateTable"], Resource = [
      "arn:aws:glue:${local.scope}:catalog", aws_glue_catalog_database.layer[each.value.layer].arn,
      "arn:aws:glue:${local.scope}:table/${aws_glue_catalog_database.layer[each.value.layer].name}/dev_${each.value.layer}_*"
    ] },
    # Streams vary with job runs; the prefix is restricted to this environment.
    { Sid = "DevGlueLogs", Effect = "Allow", Action = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"], Resource = "arn:aws:logs:${local.scope}:log-group:dev_broker_glue/*" }
    ], [for stmt in [
      { Sid = "CleanSparkScratch", Effect = "Allow", Action = "s3:DeleteObject", Resource = ["${local.bucket}/std/*/_staging/*"] },
      { Sid = "RunDevRawCrawlers", Effect = "Allow", Action = ["glue:StartCrawler", "glue:GetCrawler", "glue:ListCrawls"], Resource = [for name in values(local.raw_crawler_names) : "arn:aws:glue:${local.scope}:crawler/${name}"] },
      { Sid = "RunDevJobs", Effect = "Allow", Action = ["glue:StartJobRun", "glue:GetJobRun", "glue:GetJobRuns", "glue:BatchStopJobRun"], Resource = [for j in values(local.jobs) : "arn:aws:glue:${local.scope}:job/${j.name}"] },
      { Sid = "ReadDevRawPartitions", Effect = "Allow", Action = ["glue:GetPartition", "glue:GetPartitions", "glue:BatchGetPartition"], Resource = concat(["arn:aws:glue:${local.scope}:catalog", aws_glue_catalog_database.layer["raw"].arn], [for id in keys(local.csv_sources) : "arn:aws:glue:${local.scope}:table/dev_broker_raw_db/dev_raw_${id}"]) },
      { Sid = "CrawlerLogGroup", Effect = "Allow", Action = "logs:CreateLogGroup", Resource = "arn:aws:logs:${local.scope}:log-group:/aws-glue/crawlers" },
      { Sid = "CrawlerLogStreams", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = [for name in values(local.raw_crawler_names) : "arn:aws:logs:${local.scope}:log-group:/aws-glue/crawlers:log-stream:${name}*"] }
    ] : stmt if each.key == "runtime"])
  })
}