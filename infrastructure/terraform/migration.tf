# DEV address migrations. These preserve resources when the DEV backend is
# reinitialized from this shared root.
moved {
  from = aws_s3_bucket.lake
  to   = aws_s3_bucket.lake[0]
}

moved {
  from = aws_s3_bucket_public_access_block.lake
  to   = aws_s3_bucket_public_access_block.lake[0]
}

moved {
  from = aws_s3_bucket_server_side_encryption_configuration.lake
  to   = aws_s3_bucket_server_side_encryption_configuration.lake[0]
}

moved {
  from = aws_glue_crawler.std_atlas
  to   = aws_glue_crawler.std["std_atlas_broker_master"]
}

moved {
  from = aws_iam_role.atlas_copy
  to   = aws_iam_role.std_publish
}

moved {
  from = aws_iam_role_policy.atlas_copy
  to   = aws_iam_role_policy.std_publish
}

moved {
  from = aws_iam_role_policy.atlas_catalog
  to   = aws_iam_role_policy.runtime
}

moved {
  from = aws_athena_workgroup.dev[0]
  to   = aws_athena_workgroup.environment
}

moved {
  from = aws_scheduler_schedule_group.dev[0]
  to   = aws_scheduler_schedule_group.environment
}

moved {
  from = aws_iam_role.scheduler[0]
  to   = aws_iam_role.scheduler
}

moved {
  from = aws_iam_role_policy.scheduler[0]
  to   = aws_iam_role_policy.scheduler
}

# PROD address migrations for resources that keep the same physical names.
moved {
  from = aws_glue_job.standardized["atlas_broker_master"]
  to   = aws_glue_job.pipeline["atlas_broker_master"]
}

moved {
  from = aws_glue_job.standardized["beacon_brokerages"]
  to   = aws_glue_job.pipeline["beacon_brokerages"]
}

moved {
  from = aws_glue_job.standardized["brokertrack_access_export"]
  to   = aws_glue_job.pipeline["brokertrack_access_export"]
}

moved {
  from = aws_glue_job.standardized["broker_contacts_excel_export"]
  to   = aws_glue_job.pipeline["broker_contacts_excel_export"]
}

moved {
  from = aws_glue_job.std_quality
  to   = aws_glue_job.pipeline["dq"]
}

moved {
  from = aws_s3_object.folder_marker
  to   = aws_s3_object.marker
}

# The four former PROD per-dataset workflows are intentionally retained in AWS
# during migration. After the shared broker_etl_workflow is validated, remove
# them through a separately reviewed production change.
removed {
  from = aws_sfn_state_machine.std_then_quality
  lifecycle { destroy = false }
}