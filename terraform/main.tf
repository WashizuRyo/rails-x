terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region              = "ap-northeast-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Project = "practice-terraform"
    }
  }
}

provider "aws" {
  alias               = "us_east_1"
  region              = "us-east-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Project = "practice-terraform"
    }
  }
}

variable "aws_account_id" {
  type        = string
  description = "AWS account ID confirmed with aws sts get-caller-identity."
}
