environment           = "dev"
data_bucket_name      = "dev-broker-730335571595-ca-central-1-an"
manage_data_bucket    = true
runtime_role_name     = "dev_broker_etl_runtime"
deployment_role_name  = "dev_broker_etl_deploy"
publisher_role_name   = "dev_broker_std_publisher"
athena_workgroup_name = "dev_broker_workgroup"

glue_database_names = {
  raw = "dev_broker_raw_db"
  std = "dev_broker_std_db"
  cur = "dev_broker_cur_db"
}

raw_crawler_names = {
  beacon_brokerages         = "dev_raw_beacon_crawler"
  brokertrack_access_export = "dev_raw_brokertrack_crawler"
}