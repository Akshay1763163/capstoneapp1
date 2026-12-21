terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project  = "claims-processing"
      Owner    = "akshay"
      Capstone = "CAP04"
      Env      = "dev"
      Expiry   = "2027-01-31"
    }
  }
}

data "aws_caller_identity" "me" {}
data "aws_availability_zones" "available" {
  state = "available"
}
