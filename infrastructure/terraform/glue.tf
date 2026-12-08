resource "aws_glue_catalog_database" "layer" {
  for_each = var.glue_database_names

  catalog_id = data.aws_caller_identity.current.account_id
  name       = each.value
  tags       = local.tags

  lifecycle {
    prevent_destroy = true
  }
}