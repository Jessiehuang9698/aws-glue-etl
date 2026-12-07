import sys
from uuid import UUID, uuid4

from pyspark.context import SparkContext
from pyspark.sql.functions import (
    col,
    trim,
    upper,
    lower,
    initcap,
    lpad,
    regexp_replace,
    when,
    lit,
    length,
    expr,
    coalesce
)

from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions


# --------------------------------------------------
# 1. Initialize Glue
# --------------------------------------------------

sc = SparkContext.getOrCreate()
glueContext = GlueContext(sc)
spark = glueContext.spark_session


# --------------------------------------------------
# 2. S3 paths
# --------------------------------------------------

# Supply the lake bucket from Terraform and the relative key/prefix from datasets.yaml.
args = getResolvedOptions(sys.argv, ["LAKE_BUCKET", "SOURCE_KEY", "STD_PREFIX"])
bucket = args["LAKE_BUCKET"]
input_key = args["SOURCE_KEY"]
std_prefix = args["STD_PREFIX"].rstrip("/")
if not bucket or "/" in bucket or not input_key.startswith("raw/") or input_key.endswith("/"):
    raise ValueError("Expected a bucket name and a raw/ source object key.")
if not std_prefix.startswith("std/") or any(
    part in ("", ".", "..") for path in (input_key, std_prefix) for part in path.split("/")
):
    raise ValueError("Expected canonical raw/ and std/ paths with a dataset-specific destination.")
input_path = f"s3://{bucket}/{input_key}"
# Stage a new snapshot. Validation and Catalog publication are separate steps.
snapshot_id = (UUID(getResolvedOptions(sys.argv, ["SNAPSHOT_ID"])["SNAPSHOT_ID"]).hex
               if "--SNAPSHOT_ID" in sys.argv else uuid4().hex)
output_path = f"s3://{bucket}/{std_prefix}/_staging/run_id={snapshot_id}/"


# --------------------------------------------------
# 3. Read source CSV
# --------------------------------------------------

if bucket.startswith("dev-"):
    import boto3
    from raw_catalog_reader import read_dev_raw

    catalog_args = getResolvedOptions(sys.argv, ["RAW_DATABASE", "RAW_TABLE", "RAW_COLUMNS"])
    raw_df = read_dev_raw(glueContext, boto3.client("glue"), args, catalog_args)
else:
    # Preserve the existing production reader until its separate migration.
    raw_df = (
        spark.read
        .option("header", "true")
        .option("inferSchema", "false")
        .option("encoding", "UTF-8")
        .option("mode", "PERMISSIVE")
        .option("quote", '"')
        .option("escape", '"')
        .csv(input_path)
    )

print("Source record count:", raw_df.count())

raw_df.printSchema()


# --------------------------------------------------
# 4. Apply standardization
# --------------------------------------------------

brokertrack_df = raw_df.select(

    # Broker code: trim and pad to 6 digits
    when(
        trim(col("brokerno")).rlike(r"^\d+$"),
        lpad(trim(col("brokerno")), 6, "0")
    ).otherwise(
        trim(col("brokerno"))
    ).alias("BROKER_CODE"),

    # Brokerage name
    upper(
        trim(col("brokername"))
    ).alias("BROKERAGE_NAME"),

    # Contact name
    initcap(
        trim(col("contactname"))
    ).alias("CONTACT_NAME"),

    # Email
    lower(
        trim(col("email"))
    ).alias("EMAIL"),

    # Phone:
    # Remove brackets, hyphens, spaces and other non-digits.
    # Format valid 10-digit numbers as 902-555-0132.
    # Return NULL for invalid phone numbers.
    when(
        length(
            regexp_replace(trim(col("phone")), r"\D", "")
        ) == 10,

        regexp_replace(
            regexp_replace(trim(col("phone")), r"\D", ""),
            r"(\d{3})(\d{3})(\d{4})",
            "$1-$2-$3"
        )

    ).otherwise(
        lit(None).cast("string")
    ).alias("PHONE"),

    # Active flag:
    # -1 / Y = ACTIVE
    #  0 / N = INACTIVE
    when(
        upper(trim(col("activeflag"))).isin("-1", "Y"),
        lit("ACTIVE")
    ).when(
        upper(trim(col("activeflag"))).isin("0", "N"),
        lit("INACTIVE")
    ).otherwise(
        lit(None).cast("string")
    ).alias("STATUS"),
    coalesce(
        expr("cast(try_to_timestamp(trim(lastupdated), 'yyyy-MM-dd') as date)"),
        expr("cast(try_to_timestamp(trim(lastupdated), 'MMMM d yyyy') as date)")
    ).alias("LAST_UPDATED_DATE")

)


# --------------------------------------------------
# 5. Basic validation
# --------------------------------------------------

print("Standardized record count:", brokertrack_df.count())

brokertrack_df.printSchema()

brokertrack_df.show(10, truncate=False)


# --------------------------------------------------
# 6. Write standardized Parquet
# --------------------------------------------------

(
    brokertrack_df.write
    .mode("errorifexists")
    .format("parquet")
    .option("compression", "snappy")
    .save(output_path)
)


# --------------------------------------------------
# 7. Completion
# --------------------------------------------------

print("BrokerTrack ETL completed successfully.")
print(f"Output location: {output_path}")