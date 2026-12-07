"""Check one completed standardized Parquet snapshot; never modify it."""

import json
import sys
from uuid import UUID

from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from std_key_check import check_unique_key


def main():
    args = getResolvedOptions(sys.argv, ["LAKE_BUCKET", "STD_RULES", "STD_TABLE", "SNAPSHOT_ID"])
    table = args["STD_TABLE"]
    rule = json.loads(args["STD_RULES"])[table]
    snapshot_id = UUID(args["SNAPSHOT_ID"]).hex
    prefix = rule["prefix"].rstrip("/")
    uri = f"s3://{args['LAKE_BUCKET']}/{prefix}/_staging/run_id={snapshot_id}/"
    print(f"Checking table={table} snapshot_id={snapshot_id} path={uri}")
    spark = GlueContext(SparkContext.getOrCreate()).spark_session
    check_unique_key(spark.read.parquet(uri), table, json.dumps(rule["unique_key"]))


if __name__ == "__main__":
    main()