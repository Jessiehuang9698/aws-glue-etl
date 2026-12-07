variable "enable_daily_schedules" {
  description = "Opt in only after DEV scripts, inputs, permissions, and a manual workflow run have been verified. Dataset enabled must also be true."
  type        = bool
  default     = false
}

resource "aws_scheduler_schedule_group" "dev" {
  count = var.atlas_only ? 0 : 1
  name  = "dev_broker_daily"
  tags  = local.tags
}

resource "aws_iam_role" "scheduler" {
  count = var.atlas_only ? 0 : 1
  name  = "dev_broker_scheduler"
  tags  = local.tags
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Principal = { Service = "scheduler.amazonaws.com" }, Action = "sts:AssumeRole", Condition = {
      ArnEquals = { "aws:SourceArn" = aws_scheduler_schedule_group.dev[0].arn }, StringEquals = { "aws:SourceAccount" = var.expected_account_id }
    }
  }] })
}

resource "aws_iam_role_policy" "scheduler" {
  count = var.atlas_only ? 0 : 1
  name  = "dev_start_broker_workflow"
  role  = aws_iam_role.scheduler[0].id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Action = "states:StartExecution", Resource = aws_sfn_state_machine.pipeline.arn
  }] })
}

resource "aws_scheduler_schedule" "dataset" {
  for_each                     = { for id, d in local.datasets : id => d if !var.atlas_only }
  name                         = "dev_daily_${each.key}"
  group_name                   = aws_scheduler_schedule_group.dev[0].name
  schedule_expression          = "cron(0 6 * * ? *)"
  schedule_expression_timezone = "America/Toronto"
  state                        = var.enable_daily_schedules && each.value.enabled ? "ENABLED" : "DISABLED"
  flexible_time_window { mode = "OFF" }
  target {
    arn      = aws_sfn_state_machine.pipeline.arn
    role_arn = aws_iam_role.scheduler[0].arn
    input    = jsonencode({ dataset = each.key })
  }
  depends_on = [aws_iam_role_policy.scheduler]
}