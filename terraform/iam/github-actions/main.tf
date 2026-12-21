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

variable "ec2_instance_id" {
  type        = string
  description = "Production Rails EC2 instance ID, matching KAMAL_EC2_HOST in GitHub."
}

provider "aws" {
  region              = local.region
  allowed_account_ids = [var.aws_account_id]
}

locals {
  region = "ap-northeast-1"

  github_oidc_host = "token.actions.githubusercontent.com"
  # GitHub's immutable subject includes the repository owner and repository IDs.
  deploy_subject = "repo:WashizuRyo@124658697/rails-x@1396953156:environment:production"

  instance_arn   = "arn:aws:ec2:${local.region}:${var.aws_account_id}:instance/${var.ec2_instance_id}"
  repository_arn = "arn:aws:ecr:${local.region}:${var.aws_account_id}:repository/practice-terraform-rails"
  sessions_arn   = "arn:aws:ssm:${local.region}:${var.aws_account_id}:session/*"
}

data "aws_iam_openid_connect_provider" "github" {
  arn = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${local.github_oidc_host}"
}

data "aws_secretsmanager_secret" "production" {
  name = "rails-x/production"
}

resource "aws_iam_role" "github_deploy" {
  name        = "rails-x-github-deploy"
  description = "Rails X main production deployments from GitHub Actions"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = data.aws_iam_openid_connect_provider.github.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.github_oidc_host}:aud" = "sts.amazonaws.com"
          "${local.github_oidc_host}:sub" = local.deploy_subject
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "production_deploy" {
  name = "RailsXProductionDeploy"
  role = aws_iam_role.github_deploy.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = "ecr:GetAuthorizationToken"
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.region } }
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:DescribeImages",
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
        ]
        Resource = local.repository_arn
      },
      {
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = data.aws_secretsmanager_secret.production.arn
      },
      {
        Effect    = "Allow"
        Action    = "ec2-instance-connect:SendSSHPublicKey"
        Resource  = local.instance_arn
        Condition = { StringEquals = { "ec2:osuser" = "ubuntu" } }
      },
      {
        Effect = "Allow"
        Action = "ssm:StartSession"
        Resource = [
          local.instance_arn,
          "arn:aws:ssm:${local.region}::document/AWS-StartSSHSession",
        ]
      },
      {
        Effect    = "Allow"
        Action    = ["ssmmessages:OpenDataChannel", "ssm:TerminateSession"]
        Resource  = local.sessions_arn
        Condition = { StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = "$${aws:userid}" } }
      },
    ]
  })
}
