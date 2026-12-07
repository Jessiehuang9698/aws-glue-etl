import sys
from uuid import UUID, uuid4
import boto3
import csv
import io

from pyspark.context import SparkContext
from pyspark.sql.types import (
    StructType,
    StructField,
    StringType
)

from awsglue.context import GlueContext
from awsglue.utils import getResolvedOptions

from pyspark.sql.functions import (
    col,
    substring,
    trim,
    length,
    upper,
    lower,
    to_date,
    when,
    lit,
    lpad,
    regexp_replace, 
    concat
)

# --------------------------------------------------
# 1. Initialize Glue
# --------------------------------------------------

sc = SparkContext.getOrCreate()
glueContext = GlueContext(sc)
spark = glueContext.spark_session

# --------------------------------------------------
# 2. S3 configuration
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
# Stage a new snapshot. Validation and Catalog publication are separate steps.
snapshot_id = (UUID(getResolvedOptions(sys.argv, ["SNAPSHOT_ID"])["SNAPSHOT_ID"]).hex
               if "--SNAPSHOT_ID" in sys.argv else uuid4().hex)
output_path = f"s3://{bucket}/{std_prefix}/_staging/run_id={snapshot_id}/"

# --------------------------------------------------
# 3. Read CSV from S3
# --------------------------------------------------

s3 = boto3.client("s3")

response = s3.get_object(
    Bucket=bucket,
    Key=input_key
)

text_stream = io.TextIOWrapper(
    response["Body"],
    encoding="utf-8-sig",
    newline=""
)

reader = csv.reader(text_stream)

# --------------------------------------------------
# 4. Skip first 3 rows and read original headers
# --------------------------------------------------

for _ in range(3):
    next(reader, None)

headers = next(reader)

expected_headers = [
    "Brokerage",
    "Contact (Last, First)",
    "Title",
    "Email",
    "Phone",
    "Broker ID",
    "Comments"
]

if headers != expected_headers:
    raise ValueError(f"Unexpected CSV headers: {headers}")

# --------------------------------------------------
# 5. Read data rows
# --------------------------------------------------

data_rows = []

for row_number, row in enumerate(reader, start=5):

    if not row or all(value.strip() == "" for value in row):
        continue

    if len(row) != len(headers):
        raise ValueError(
            f"Invalid row {row_number}: "
            f"Expected {len(headers)} columns, "
            f"got {len(row)}"
        )

    data_rows.append([
        value.strip() for value in row
    ])

print(f"Records loaded: {len(data_rows)}")

# ---------------------------------------------------------------------
# 6. Create Spark DataFrame with renamed columns and standardized data
# ---------------------------------------------------------------------

schema = StructType([
    StructField(column, StringType(), True)
    for column in expected_headers
])

contacts_df = spark.createDataFrame(
    data_rows,
    schema=schema
)

print("Original partitions:", contacts_df.rdd.getNumPartitions())
print("Columns:", contacts_df.columns)


# --------------------------------------------------
# 7. standardized
# --------------------------------------------------

contacts_df = contacts_df.select(

    # Brokerage
    upper(trim(col("Brokerage"))).alias("BROKERAGE_NAME"),

    # Contact details
    trim(col("Contact (Last, First)")).alias("CONTACT_NAME"),

    trim(col("Title")).alias("TITLE"),

    lower(trim(col("Email"))).alias("EMAIL"),

    # Phone: format valid 10-digit numbers
    when(
        regexp_replace(trim(col("Phone")), r"\D", "").rlike(r"^\d{10}$"),
        regexp_replace(
            regexp_replace(trim(col("Phone")), r"\D", ""),
            r"(\d{3})(\d{3})(\d{4})",
            "$1-$2-$3"
        )
    ).otherwise(
        trim(col("Phone"))
    ).alias("PHONE"),

    # Broker ID: pad numeric-only IDs to 6 digits
    when(
        trim(col("Broker ID")).rlike(r"^\d+$"),
        lpad(trim(col("Broker ID")), 6, "0")
    ).otherwise(
        trim(col("Broker ID"))
    ).alias("BROKER_CODE"),

    # Comments
    trim(col("Comments")).alias("COMMENTS")
)

contacts_df = contacts_df.filter(col("BROKERAGE_NAME") != "TOTAL CONTACTS: 22")
# --------------------------------------------------
# 8. Write standardized Parquet to S3
# --------------------------------------------------

contacts_output_df = contacts_df.coalesce(1)

print("Output partitions:", contacts_output_df.rdd.getNumPartitions())

contacts_output_df.write \
    .mode("errorifexists") \
    .format("parquet") \
    .option("compression", "snappy") \
    .save(output_path)

print("Contact List ETL completed.")
print(f"Output: {output_path}")