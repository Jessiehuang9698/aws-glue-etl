# Independent root: the backend bucket cannot store its own initial state.
terraform {
  required_version = ">= 1.10.0, < 2.0.0"
  backend "local" {
    path = "bootstrap.terraform.tfstate"
  }
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}