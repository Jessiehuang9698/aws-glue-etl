locals {
  workflow_name = "dev_broker_etl_workflow"
  crawl_list    = { Type = "Task", Resource = "arn:aws:states:::aws-sdk:glue:listCrawls", Parameters = { "CrawlerName.$" = "$.crawler", MaxResults = 1 } }
  workflow = {
    StartAt = "SelectDataset", TimeoutSeconds = 14400
    States = merge({ for id, d in local.datasets : "Configure_${id}" => {
      Type = "Pass", Parameters = { "snapshot.$" = "States.UUID()", job = local.jobs[id].name, table = d.output.table, crawler = lookup(local.raw_crawler_names, id, "") }
      Next = d.pipeline.scenario == "standard" ? "PreviousCrawl" : "Standardize"
      } }, {
      SelectDataset  = { Type = "Choice", Choices = [for id in keys(local.datasets) : { Variable = "$.dataset", StringEquals = id, Next = "Configure_${id}" }], Default = "InvalidDataset" }
      InvalidDataset = { Type = "Fail", Error = "UnknownDataset" }
      }, { for k, v in {
        PreviousCrawl = merge(local.crawl_list, { ResultPath = "$.previous", Next = "StartCrawler" })
        StartCrawler  = { Type = "Task", Resource = "arn:aws:states:::aws-sdk:glue:startCrawler", Parameters = { "Name.$" = "$.crawler" }, ResultPath = null, Next = "WaitForCrawl" }
        WaitForCrawl  = { Type = "Wait", Seconds = 30, Next = "LatestCrawl" }
        LatestCrawl   = merge(local.crawl_list, { ResultPath = "$.latest", Next = "FreshCrawl" })
        FreshCrawl = { Type = "Choice", Choices = [
          { Variable = "$.latest.Crawls[0].CrawlId", IsPresent = false, Next = "WaitForCrawl" },
          { And = [{ Variable = "$.previous.Crawls[0].CrawlId", IsPresent = true }, { Variable = "$.latest.Crawls[0].CrawlId", StringEqualsPath = "$.previous.Crawls[0].CrawlId" }], Next = "WaitForCrawl" }
        ], Default = "CrawlOutcome" }
        CrawlOutcome = { Type = "Choice", Choices = [
          { Variable = "$.latest.Crawls[0].State", StringEquals = "SUCCEEDED", Next = "Standardize" },
          { Variable = "$.latest.Crawls[0].State", StringEquals = "RUNNING", Next = "WaitForCrawl" }
        ], Default = "CrawlFailed" }
        CrawlFailed = { Type = "Fail", Error = "RawCrawlNotSuccessful" }
      } : k => v if length(local.csv_sources) > 0 }, {
      Standardize   = { Type = "Task", Resource = "arn:aws:states:::glue:startJobRun.sync", Parameters = { "JobName.$" = "$.job", Arguments = { "--SNAPSHOT_ID.$" = "$.snapshot" } }, ResultPath = null, Next = "CheckSnapshot" }
      CheckSnapshot = { Type = "Task", Resource = "arn:aws:states:::glue:startJobRun.sync", Parameters = { JobName = local.dq_name, Arguments = { "--SNAPSHOT_ID.$" = "$.snapshot", "--STD_TABLE.$" = "$.table" } }, End = true }
    })
  }
}

resource "aws_sfn_state_machine" "pipeline" {
  name       = local.workflow_name
  role_arn   = data.aws_iam_role.runtime.arn
  type       = "STANDARD"
  definition = jsonencode(local.workflow)
  depends_on = [aws_iam_role_policy.dev, aws_glue_job.pipeline, aws_glue_crawler.raw_csv]
  tags       = local.tags
}