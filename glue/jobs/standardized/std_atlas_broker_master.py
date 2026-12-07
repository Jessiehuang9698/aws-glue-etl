import sys
from uuid import UUID, uuid4
from pyspark.context import SparkContext
from pyspark.sql.functions import (
    col,
    substring,
    trim,
    length,
    upper,
    to_date,
    when,
    lit,
    lpad,
    regexp_replace, 
    concat,
    count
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
# 3. Read fixed-width text file
# --------------------------------------------------

raw_df = spark.read.text(input_path)

# Keep records with exactly 88 characters.
valid_df = raw_df.filter(length(col("value")) == 88)

# Exclude trailer record.
data_df = valid_df.filter(
    substring(col("value"), 1, 6) != "999999"
)


# --------------------------------------------------
# 4. Extract fixed-width fields
# --------------------------------------------------

atlas_df = data_df.select(
    substring(col("value"), 1, 6).alias("BROKER_CODE"),
    substring(col("value"), 7, 40).alias("BROKERAGE_NAME"),
    substring(col("value"), 47, 6).alias("GROUP_CODE"),
    substring(col("value"), 53, 1).alias("STATUS"),
    substring(col("value"), 54, 8).alias("EFF_DT"),
    substring(col("value"), 62, 8).alias("TERM_DT"),
    substring(col("value"), 70, 2).alias("PROV"),
    substring(col("value"), 72, 6).alias("POSTAL"),
    substring(col("value"), 78, 10).alias("PHONE"),
    substring(col("value"), 88, 1).alias("LANG")
)


# --------------------------------------------------
# 5. Apply standardization
# --------------------------------------------------

atlas_df = atlas_df.select(

    # Broker identifiers: retain as strings
    when(length(trim(col("BROKER_CODE"))) > 0,
         lpad(trim(col("BROKER_CODE")), 6, "0")).alias("BROKER_CODE"),

    # Text fields
    upper(trim(col("BROKERAGE_NAME"))).alias("BROKERAGE_NAME"),

    lpad(trim(col("GROUP_CODE")), 6, "0").alias("GROUP_CODE"),

    upper(trim(col("STATUS"))).alias("STATUS"),

    # Dates
    to_date(
        trim(col("EFF_DT")), "yyyyMMdd"
    ).alias("EFFECTIVE_DATE"),

    when(
        trim(col("TERM_DT")).isin("99991231", "00000000"), # need confirm
        lit(None).cast("date")
    ).otherwise(
        to_date(trim(col("TERM_DT")), "yyyyMMdd")
    ).alias("TERMINATE_DATE"),

    # Location
    upper(trim(col("PROV"))).alias("PROVINCE"),

    regexp_replace(
        upper(trim(col("POSTAL"))),
        r"^([A-Z]\d[A-Z])\s*(\d[A-Z]\d)$",
        "$1 $2"
    ).alias("POSTAL_CODE"),

    # Contact details
    when(
    regexp_replace(trim(col("PHONE")), r"\D", "").rlike(r"^\d{10}$"),
    regexp_replace(
        regexp_replace(trim(col("PHONE")), r"\D", ""),
        r"(\d{3})(\d{3})(\d{4})",
        "$1-$2-$3"
        )
    ).otherwise(
        trim(col("PHONE"))
    ).alias("PHONE"),

    upper(trim(col("LANG"))).alias("LANGUAGE")
)


# --------------------------------------------------
# 6. Basic validation
# --------------------------------------------------

print("Total standardized records:", atlas_df.count())

atlas_df.printSchema()
atlas_df.show(10, truncate=False)


# --------------------------------------------------
# 8. Write standardized Parquet
# --------------------------------------------------

atlas_df.write \
    .mode("errorifexists") \
    .format("parquet") \
    .option("compression", "snappy") \
    .save(output_path)

print("Atlas Broker Master ETL completed.")
print(f"Output location: {output_path}")