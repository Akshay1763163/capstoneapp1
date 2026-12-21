terraform {
  backend "s3" {
    bucket         = "cap04-akshay-tfstate-457553344094"
    key            = "aws/terraform.tfstate"
    region         = "eu-west-1"
    dynamodb_table = "cap04-akshay-tflock"
    encrypt        = true
  }
}
