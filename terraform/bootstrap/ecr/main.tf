terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "aws_account_id" {
  type        = string
  description = "AWS account ID confirmed with aws sts get-caller-identity."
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

resource "aws_ecr_repository" "rails" {
  name = "practice-terraform-rails"
  # Kamal updates latest on each build and uses immutable version tags for deploys.
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"

  image_tag_mutability_exclusion_filter {
    filter      = "latest"
    filter_type = "WILDCARD"
  }
}

resource "aws_ecr_lifecycle_policy" "rails" {
  repository = aws_ecr_repository.rails.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Retain the three most recently pushed images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 3
      }
      action = {
        type = "expire"
      }
    }]
  })
}
