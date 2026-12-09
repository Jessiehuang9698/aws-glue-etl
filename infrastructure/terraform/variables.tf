variable "environment" {
  type     = string
  nullable = false
  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be dev or prod."
  }
}

variable "aws_region" {
  type    = string
  default = "ca-central-1"
}

variable "expected_account_id" {
  type    = string
  default = "730335571595"
}

variable "data_bucket_name" {
  type     = string
  nullable = false
}

variable "manage_data_bucket" {
  type    = bool
  default = false
}

variable "glue_database_names" {
  type = object({ raw = string, std = string, cur = string })
}

variable "runtime_role_name" {
  type     = string
  nullable = false
}

variable "deployment_role_name" {
  type     = string
  nullable = false
}

variable "athena_workgroup_name" {
  type     = string
  nullable = false
}

variable "publisher_role_name" {
  type     = string
  nullable = false
}

variable "publisher_policy_name" {
  type     = string
  nullable = false
}

variable "runtime_policy_name" {
  type     = string
  nullable = false
}

variable "raw_crawler_names" {
  type = map(string)
}

variable "scripts_prefix" {
  type    = string
  default = "scripts"
}

variable "enable_daily_schedules" {
  type    = bool
  default = false
}

variable "schedule_expression" {
  type    = string
  default = "cron(0 6 * * ? *)"
}

variable "schedule_timezone" {
  type    = string
  default = "America/Toronto"
}