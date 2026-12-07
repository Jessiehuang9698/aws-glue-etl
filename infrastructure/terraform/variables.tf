variable "aws_region" {
  description = "AWS region containing the data platform."
  type        = string
  default     = "ca-central-1"
  nullable    = false
}

variable "expected_account_id" {
  description = "Only this AWS account may be used by the provider."
  type        = string
  default     = "730335571595"
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{12}$", var.expected_account_id))
    error_message = "The expected AWS account ID must contain exactly 12 digits."
  }
}

variable "data_bucket_name" {
  description = "Name of the existing data lake bucket, not an ARN or S3 URI."
  type        = string
  default     = "broker-730335571595-ca-central-1-an"
  nullable    = false
}

variable "glue_database_names" {
  description = "Names of the Glue catalog databases managed by this module, keyed by layer."
  type = object({
    raw = string
    std = string
    cur = string
  })
  default = {
    raw = "broker_raw_db"
    std = "broker_std_db"
    cur = "broker_cur_db"
  }
  nullable = false

  validation {
    condition = alltrue([
      for name in values(var.glue_database_names) : try(trimspace(name) != "" && trimspace(name) == name, false)
    ]) && length(distinct(values(var.glue_database_names))) == 3
    error_message = "Provide three distinct, nonempty database names without surrounding whitespace."
  }
}