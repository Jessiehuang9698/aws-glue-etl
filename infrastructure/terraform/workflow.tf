locals {
  run_crawler = {
    Type = "Task", Resource = "arn:aws:states:::states:startExecution.sync:2"
    Parameters = { StateMachineArn = aws_sfn_state_machine.crawler.arn, Input = {
      "crawler.$" = "$.crawler", "AWS_STEP_FUNCTIONS_STARTED_BY_EXECUTION_ID.$" = "$$.Execution.Id"
    } }
    ResultPath = null
  }
  workflow = {
    StartAt = "SelectDataset", TimeoutSeconds = 14400
    States = merge({ for id, d in local.datasets : "Configure_${id}" => {
      Type = "Pass", Parameters = {
        "snapshot.$" = "States.UUID()", job = local.jobs[id].name, table = d.output.table
        crawler      = lookup(local.raw_crawler_names, id, ""), std_crawler = local.std_crawler_names[d.output.table]
      }
      Next = d.pipeline.scenario == "standard" ? "RAW-Crawler" : "Standardize"
      } }, {
      SelectDataset   = { Type = "Choice", Choices = [for id in keys(local.datasets) : { Variable = "$.dataset", StringEquals = id, Next = "Configure_${id}" }], Default = "InvalidDataset" }
      InvalidDataset  = { Type = "Fail", Error = "UnknownDataset" }
      RAW-Crawler     = merge(local.run_crawler, { Next = "Standardize" })
      Standardize     = { Type = "Task", Resource = "arn:aws:states:::glue:startJobRun.sync", Parameters = { "JobName.$" = "$.job", Arguments = { "--SNAPSHOT_ID.$" = "$.snapshot" } }, ResultPath = null, Next = "STD-DataQuality" }
      STD-DataQuality = { Type = "Task", Resource = "arn:aws:states:::glue:startJobRun.sync", Parameters = { JobName = local.dq_name, Arguments = { "--SNAPSHOT_ID.$" = "$.snapshot", "--STD_TABLE.$" = "$.table" } }, ResultPath = null, Next = "STD-Crawler" }
      STD-Crawler = merge(local.run_crawler, {
        Parameters = { StateMachineArn = aws_sfn_state_machine.crawler.arn, Input = {
          "crawler.$" = "$.std_crawler", "AWS_STEP_FUNCTIONS_STARTED_BY_EXECUTION_ID.$" = "$$.Execution.Id"
        } }
        End = true
      })
    })
  }
}

resource "aws_sfn_state_machine" "pipeline" {
  name       = local.workflow_name
  role_arn   = data.aws_iam_role.runtime.arn
  type       = "STANDARD"
  definition = jsonencode(local.workflow)
  depends_on = [aws_iam_role_policy.runtime, aws_iam_role_policy_attachment.runtime, aws_iam_role_policy.std_publish]
  tags       = local.tags
}