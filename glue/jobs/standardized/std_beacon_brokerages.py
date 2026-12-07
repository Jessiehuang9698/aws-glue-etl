import sys
from uuid import UUID, uuid4

from pyspark.context import SparkContext
from pyspark.sql.functions import (
    col,
    trim,
    upper,
    initcap,
    lpad,
    regexp_replace,
    to_date,
    when,
    lit,
    split,
    element_at, 
    length,
    coalesce,
    expr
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
        .csv(input_path)
    )

print("Source record count:", raw_df.count())


# --------------------------------------------------
# 4. Apply standardization
# --------------------------------------------------

beacon_df = raw_df.select(

    # Broker identifiers
    trim(col("brk_id")).alias("BROKER_ID"),

    upper(trim(col("legal_name"))).alias("LEGAL_NAME"),

    upper(trim(col("trade_name"))).alias("TRADE_NAME"),

    trim(col("parent_brk_id")).alias("PARENT_BROKER_ID"),

    # Status
    upper(trim(col("status"))).alias("STATUS"),

    # Dates
     coalesce(
        expr("cast(try_to_timestamp(trim(start_date), 'dd/MM/yyyy') as date)"),
        expr("cast(try_to_timestamp(trim(start_date), 'MM/dd/yyyy') as date)")
    ).alias("START_DATE"),
    
    coalesce(
        expr("cast(try_to_timestamp(trim(end_date), 'dd/MM/yyyy') as date)"),
        expr("cast(try_to_timestamp(trim(end_date), 'MM/dd/yyyy') as date)")
    ).alias("END_DATE"),

    # Address
    initcap(trim(col("address_1"))).alias("ADDRESS_1"),

    initcap(trim(col("city"))).alias("CITY"),

    upper(trim(element_at(split(col("licence_no"), "-"), 2))).alias("PROVINCE"),

    # Licence and language
    upper(trim(col("licence_no"))).alias("LICENCE_NO"),

    upper(trim(col("language"))).alias("LANGUAGE"),

    # Legacy broker code
    when(
        trim(col("legacy_code")).rlike(r"^\d+$"),
        lpad(trim(col("legacy_code")), 6, "0")
    ).otherwise(
        trim(col("legacy_code"))
    ).alias("LEGACY_BROKER_CODE"),

    # Canadian postal code: H2X1Y4 -> H2X 1Y4
    regexp_replace(
        upper(trim(col("postal_code"))),
        r"^([A-Z]\d[A-Z])\s*(\d[A-Z]\d)$",
        "$1 $2"
    ).alias("POSTAL_CODE")
)


# --------------------------------------------------
# 5. Basic validation
# --------------------------------------------------

print("Standardized record count:", beacon_df.count())

beacon_df.printSchema()

beacon_df.show(10, truncate=False)


# --------------------------------------------------
# 6. Write standardized Parquet
# --------------------------------------------------

(
    beacon_df.write
    .mode("errorifexists")
    .format("parquet")
    .option("compression", "snappy")
    .save(output_path)
)


# --------------------------------------------------
# 7. Completion
# --------------------------------------------------

print("Beacon ETL completed successfully.")
print(f"Output location: {output_path}")