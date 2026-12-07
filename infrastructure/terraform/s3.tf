resource "aws_s3_object" "folder_marker" {
  for_each = local.lake_uris

  bucket  = data.aws_s3_bucket.lake.id
  key     = "${each.key}/"
  content = ""
}