import json


def read_dev_raw(context, client, args, catalog_args):
    """Reject a wrong table, location, partitioned target or inferred non-string schema before reading."""
    database, table = catalog_args['RAW_DATABASE'], catalog_args['RAW_TABLE']
    prefix = args['SOURCE_KEY'].rsplit('/', 1)[0]
    if database != 'dev_broker_raw_db' or table != 'dev_raw_' + prefix.split('/')[-1]:
        raise ValueError('DEV Raw Catalog database/table does not match the source prefix')
    metadata = client.get_table(DatabaseName=database, Name=table)['Table']
    storage = metadata['StorageDescriptor']
    expected = [c.lower() for c in json.loads(catalog_args['RAW_COLUMNS'])]
    if not expected or storage['Location'].rstrip('/') != f"s3://{args['LAKE_BUCKET']}/{prefix}" or metadata.get('PartitionKeys'):
        raise ValueError('Unexpected Raw Catalog location or partition layout')
    if [(c['Name'].lower(), c['Type'].lower()) for c in storage['Columns']] != [(c, 'string') for c in expected]:
        raise ValueError('Unexpected Raw Catalog columns or types; identifiers must remain strings')
    return context.create_dynamic_frame.from_catalog(database=database, table_name=table).toDF()