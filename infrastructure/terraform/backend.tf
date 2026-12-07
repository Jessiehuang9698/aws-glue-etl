terraform {
  backend "s3" {
    bucket              = "broker-tfstate-730335571595-ca-central-1-an"
    key                 = "aws-glue-etl/prod/terraform.tfstate"
    region              = "ca-central-1"
    allowed_account_ids = ["730335571595"]
    encrypt             = true
    use_lockfile        = true
  }
}