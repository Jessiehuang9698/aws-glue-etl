environment           = "prod"
data_bucket_name      = "broker-730335571595-ca-central-1-an"
manage_data_bucket    = false
runtime_role_name     = "broker_etl_runtime"
deployment_role_name  = "broker_etl_deploy"
publisher_role_name   = "broker_std_publisher"
publisher_policy_name = "publish_validated_standardized_snapshot"
runtime_policy_name   = "platform-runtime"
athena_workgroup_name = "broker_workgroup"

glue_database_names = {
  raw = "broker_raw_db"
  std = "broker_std_db"
  cur = "broker_cur_db"
}

raw_crawler_names = {
  beacon_brokerages         = "crawler_raw_beacon_brokerages"
  brokertrack_access_export = "crawler_raw_brokertrack_access_export"
}