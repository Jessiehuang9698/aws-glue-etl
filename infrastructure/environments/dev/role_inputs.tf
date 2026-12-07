variable "runtime_role_name" {
  description = "Name of the existing execution role."
  type        = string
  default     = "dev_broker_etl_runtime"
  nullable    = false
  validation {
    condition     = var.runtime_role_name == "dev_broker_etl_runtime"
    error_message = "This root requires dev_broker_etl_runtime."
  }
}

variable "deployment_role_name" {
  description = "Expected already-assumed deployment role; this input does not supply credentials."
  type        = string
  default     = "dev_broker_etl_deploy"
  nullable    = false
  validation {
    condition     = var.deployment_role_name == "dev_broker_etl_deploy"
    error_message = "This root requires dev_broker_etl_deploy."
  }
}

data "aws_iam_role" "runtime" {
  name = var.runtime_role_name
}
