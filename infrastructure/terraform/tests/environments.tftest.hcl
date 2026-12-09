mock_provider "aws" {
  mock_data "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::730335571595:role/dev_broker_etl_runtime" }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "730335571595"
      arn        = "arn:aws:sts::730335571595:assumed-role/dev_broker_etl_deploy/test"
    }
  }
  mock_data "aws_s3_bucket" {
    defaults = {
      arn           = "arn:aws:s3:::broker-730335571595-ca-central-1-an"
      bucket_region = "ca-central-1"
    }
  }
}

run "dev_same_flow" {
  command = plan
  variables {
    environment           = "dev"
    data_bucket_name      = "dev-broker-730335571595-ca-central-1-an"
    manage_data_bucket    = true
    runtime_role_name     = "dev_broker_etl_runtime"
    deployment_role_name  = "dev_broker_etl_deploy"
    publisher_role_name   = "dev_broker_std_publisher"
    publisher_policy_name = "copy_validated_atlas_object"
    runtime_policy_name   = "dev_atlas_standardized_catalog"
    athena_workgroup_name = "dev_broker_workgroup"
    glue_database_names   = { raw = "dev_broker_raw_db", std = "dev_broker_std_db", cur = "dev_broker_cur_db" }
    raw_crawler_names     = { beacon_brokerages = "dev_raw_beacon_crawler", brokertrack_access_export = "dev_raw_brokertrack_crawler" }
  }
  assert {
    condition     = local.workflow_name == "dev_broker_etl_workflow" && local.crawler_workflow_name == "dev_broker_crawler_runner"
    error_message = "DEV resource naming is incorrect."
  }
  assert {
    condition     = local.workflow.States.Standardize.Next == "STD-DataQuality" && local.workflow.States["STD-DataQuality"].Next == "STD-Crawler" && local.workflow.States["RAW-Crawler"].Next == "Standardize"
    error_message = "DEV does not use the shared standardized flow."
  }
}

run "prod_same_flow" {
  command = plan
  variables {
    environment           = "prod"
    data_bucket_name      = "broker-730335571595-ca-central-1-an"
    manage_data_bucket    = false
    runtime_role_name     = "broker_etl_runtime"
    deployment_role_name  = "broker_etl_deploy"
    publisher_role_name   = "broker_std_publisher"
    publisher_policy_name = "publish_validated_standardized_snapshot"
    runtime_policy_name   = "platform-runtime"
    athena_workgroup_name = "broker_workgroup"
    glue_database_names   = { raw = "broker_raw_db", std = "broker_std_db", cur = "broker_cur_db" }
    raw_crawler_names     = { beacon_brokerages = "crawler_raw_beacon_brokerages", brokertrack_access_export = "crawler_raw_brokertrack_access_export" }
  }
  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "730335571595"
      arn        = "arn:aws:sts::730335571595:assumed-role/broker_etl_deploy/test"
    }
  }
  assert {
    condition     = local.workflow_name == "broker_etl_workflow" && local.crawler_workflow_name == "broker_crawler_runner"
    error_message = "PROD names must remain unprefixed."
  }
  assert {
    condition     = toset(keys(local.workflow.States)) == toset(["SelectDataset", "InvalidDataset", "Configure_atlas_broker_master", "Configure_beacon_brokerages", "Configure_brokertrack_access_export", "Configure_broker_contacts_excel_export", "RAW-Crawler", "Standardize", "STD-DataQuality", "STD-Crawler"])
    error_message = "DEV and PROD must have the same Step Functions states."
  }
}