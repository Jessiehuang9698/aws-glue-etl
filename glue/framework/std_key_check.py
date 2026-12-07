import json
from functools import reduce
from operator import or_


def check_unique_key(df, table, key_json):
    """Reject missing or repeated keys on the final STD frame; never deduplicate here."""
    keys = json.loads(key_json)
    if keys is None:
        print(f"{table}: unique_key SKIPPED (not configured)")
        return
    if (not isinstance(keys, list) or not keys
            or not all(isinstance(k, str) and k in df.columns for k in keys)
            or len(set(keys)) != len(keys)):
        raise ValueError(f"{table}: unique_key must list distinct standardized columns")

    from pyspark.sql import functions as F

    # Project internal aliases so output column names cannot collide with count().
    aliases = [f"key_{i}" for i in range(len(keys))]
    groups = df.select(*(df[k].alias(a) for k, a in zip(keys, aliases))).groupBy(*aliases).count()
    missing = reduce(or_, (F.col(a).isNull() | (F.trim(F.col(a).cast('string')) == '') for a in aliases))
    n = F.col('count')
    stats = groups.agg(
        F.sum(F.when(missing, n).otherwise(0)).alias('missing_rows'),
        F.sum(F.when(n > 1, 1).otherwise(0)).alias('duplicate_groups'),
        F.sum(F.when(n > 1, n).otherwise(0)).alias('duplicate_rows'),
    ).first().asDict()
    counts = {k: v or 0 for k, v in stats.items()}
    print(f"{table}: unique_key {keys}: {counts}")
    if any(counts.values()):
        raise RuntimeError(f"{table}: standardized unique_key failed: {counts}")