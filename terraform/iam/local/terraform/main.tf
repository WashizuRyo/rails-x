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
  description = "AWS account that hosts Rails X."
}

provider "aws" {
  region              = "ap-northeast-1"
  allowed_account_ids = [var.aws_account_id]
}

locals {
  ecr_repo_arn   = "arn:aws:ecr:ap-northeast-1:${var.aws_account_id}:repository/practice-terraform-rails"
  ssm_policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy" "ssm" {
  arn = local.ssm_policy_arn
}

data "aws_iam_policy_document" "ec2_boundary" {
  source_policy_documents = [data.aws_iam_policy.ssm.policy]

  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
    ]
    resources = [local.ecr_repo_arn]
  }

  statement {
    actions = ["ses:SendEmail", "ses:SendRawEmail"]
    # While the account is in the SES sandbox, SES also authorizes the recipient's identity.
    resources = ["arn:aws:ses:ap-northeast-1:${var.aws_account_id}:identity/*"]

    condition {
      test     = "StringEquals"
      variable = "ses:FromAddress"
      values   = ["no-reply@rails-x.washizu.link"]
    }
  }

  statement {
    actions   = ["s3:PutObject"]
    resources = ["arn:aws:s3:::rails-x-db-backups-${var.aws_account_id}/*"]
  }

  statement {
    actions   = ["cloudwatch:PutMetricData"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "cloudwatch:namespace"
      values   = ["RailsX/DatabaseBackup"]
    }
  }
}

resource "aws_iam_policy" "ec2_boundary" {
  name = "rails-x-ec2-boundary"
  # Changing the description would replace the policy while the EC2 role uses it, so it omits SES, S3, and CloudWatch.
  description = "Limits the Rails X EC2 role to Systems Manager and ECR pull access."
  policy      = data.aws_iam_policy_document.ec2_boundary.json
}

resource "aws_iam_user" "terraform" {
  name = "rails-x-terraform"
}

resource "aws_iam_user_policy_attachment" "sign_in" {
  for_each = toset([
    "arn:aws:iam::aws:policy/IAMUserChangePassword",
    "arn:aws:iam::aws:policy/SignInLocalDevelopmentAccess",
  ])

  user       = aws_iam_user.terraform.name
  policy_arn = each.value
}

resource "aws_iam_role" "terraform" {
  name = "rails-x-terraform"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = aws_iam_user.terraform.arn }
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
}

module "terraform_apply_policy" {
  source = "../../modules/terraform-apply-policy"

  aws_account_id = var.aws_account_id
}

resource "aws_iam_role_policy" "infrastructure" {
  name   = "RailsXInfrastructure"
  role   = aws_iam_role.terraform.name
  policy = module.terraform_apply_policy.json
}
