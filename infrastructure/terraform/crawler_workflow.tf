locals {
  crawler_workflow = {
    StartAt = "PreviousCrawl", TimeoutSeconds = 3600
    States = {
      PreviousCrawl  = { Type = "Task", Resource = "arn:aws:states:::aws-sdk:glue:listCrawls", Parameters = { "CrawlerName.$" = "$.crawler", MaxResults = 1 }, ResultPath = "$.previous", Next = "StartCrawler" }
      StartCrawler   = { Type = "Task", Resource = "arn:aws:states:::aws-sdk:glue:startCrawler", Parameters = { "Name.$" = "$.crawler" }, ResultPath = null, Next = "WaitForCrawler" }
      WaitForCrawler = { Type = "Wait", Seconds = 30, Next = "LatestCrawl" }
      LatestCrawl    = { Type = "Task", Resource = "arn:aws:states:::aws-sdk:glue:listCrawls", Parameters = { "CrawlerName.$" = "$.crawler", MaxResults = 1 }, ResultPath = "$.latest", Next = "FreshCrawl" }
      FreshCrawl = { Type = "Choice", Choices = [
        { Variable = "$.latest.Crawls[0].CrawlId", IsPresent = false, Next = "WaitForCrawler" },
        { And = [{ Variable = "$.previous.Crawls[0].CrawlId", IsPresent = true }, { Variable = "$.latest.Crawls[0].CrawlId", StringEqualsPath = "$.previous.Crawls[0].CrawlId" }], Next = "WaitForCrawler" }
      ], Default = "CrawlerOutcome" }
      CrawlerOutcome = { Type = "Choice", Choices = [
        { Variable = "$.latest.Crawls[0].State", StringEquals = "RUNNING", Next = "WaitForCrawler" },
        { Variable = "$.latest.Crawls[0].State", StringEquals = "SUCCEEDED", Next = "CrawlerSucceeded" }
      ], Default = "CrawlerFailed" }
      CrawlerFailed = { Type = "Fail", Error = "CrawlerNotSuccessful" }, CrawlerSucceeded = { Type = "Succeed" }
    }
  }
}

resource "aws_sfn_state_machine" "crawler" {
  name       = local.crawler_workflow_name
  role_arn   = data.aws_iam_role.runtime.arn
  type       = "STANDARD"
  definition = jsonencode(local.crawler_workflow)
  depends_on = [aws_iam_role_policy.runtime, aws_iam_role_policy_attachment.runtime]
  tags       = local.tags
}