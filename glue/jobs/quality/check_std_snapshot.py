"""Validate a staged snapshot and publish its accepted single-file DEV snapshot."""

import json
import sys
from uuid import UUID

from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from std_key_check import check_unique_key


def publish_snapshot(frame, bucket, snapshot_id, role, source_prefix, published_prefix, table):
    import boto3

    # Build outside the crawler target. A failed Spark write leaves the previous
    # published file untouched. Each workflow execution has its own UUID.
    prefix = f"{source_prefix.rstrip('/')}/_staging/compact/{snapshot_id}/"
    frame.coalesce(1).write.mode("overwrite").parquet(f"s3://{bucket}/{prefix}")
    s3 = boto3.client("s3")
    parts = [obj for page in s3.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=prefix)
             for obj in page.get("Contents", []) if obj["Key"].endswith(".parquet")]
    if len(parts) != 1 or not 0 < parts[0]["Size"] <= 5_000_000_000:
        raise ValueError(f"{table} publication requires one Parquet object within the single-copy size limit")
    creds = boto3.client("sts").assume_role(RoleArn=role, RoleSessionName="publish-standardized")["Credentials"]
    publisher = boto3.client("s3", aws_access_key_id=creds["AccessKeyId"],
                             aws_secret_access_key=creds["SecretAccessKey"], aws_session_token=creds["SessionToken"])
    publisher.copy_object(Bucket=bucket, Key=f"{published_prefix.rstrip('/')}/current.parquet",
                          CopySource={"Bucket": bucket, "Key": parts[0]["Key"]}, CopySourceIfMatch=parts[0]["ETag"])


def main():
    args = getResolvedOptions(sys.argv, ["LAKE_BUCKET", "STD_RULES", "STD_TABLE", "SNAPSHOT_ID"])
    table = args["STD_TABLE"]
    rule = json.loads(args["STD_RULES"])[table]
    snapshot_id = UUID(args["SNAPSHOT_ID"]).hex
    prefix = rule["prefix"].rstrip("/")
    uri = f"s3://{args['LAKE_BUCKET']}/{prefix}/_staging/run_id={snapshot_id}/"
    print(f"Checking table={table} snapshot_id={snapshot_id} path={uri}")
    spark = GlueContext(SparkContext.getOrCreate()).spark_session
    frame = spark.read.parquet(uri)
    check_unique_key(frame, table, json.dumps(rule["unique_key"]))
    role = getResolvedOptions(sys.argv, ["STD_PUBLISH_ROLE"])["STD_PUBLISH_ROLE"]
    publish_snapshot(frame, args["LAKE_BUCKET"], snapshot_id, role, rule["prefix"],
                     rule["published_prefix"], table)


if __name__ == "__main__":
    main()