resource "aws_scheduler_schedule_group" "environment" {
  name = "${local.resource_prefix}broker_daily"
  tags = local.tags
}

resource "aws_iam_role" "scheduler" {
  name = "${local.resource_prefix}broker_scheduler"
  tags = local.tags
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Principal = { Service = "scheduler.amazonaws.com" }, Action = "sts:AssumeRole"
  }] })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "${local.resource_prefix}start_broker_workflow"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{
    Effect = "Allow", Action = "states:StartExecution", Resource = aws_sfn_state_machine.pipeline.arn
  }] })
}

resource "aws_scheduler_schedule" "dataset" {
  for_each                     = local.datasets
  name                         = "${local.resource_prefix}daily_${each.key}"
  group_name                   = aws_scheduler_schedule_group.environment.name
  schedule_expression          = var.schedule_expression
  schedule_expression_timezone = var.schedule_timezone
  state                        = var.enable_daily_schedules && each.value.enabled ? "ENABLED" : "DISABLED"
  flexible_time_window { mode = "OFF" }
  target {
    arn      = aws_sfn_state_machine.pipeline.arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({ dataset = each.key })
  }
}