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
  description = "Account that owns the existing IAM user."
}

provider "aws" {
  region              = "ap-northeast-1"
  allowed_account_ids = [var.aws_account_id]
}

resource "aws_iam_user" "deployer" {
  name = "Washizu"
  path = "/"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_user_policy" "ecr" {
  name = "RailsXEcrPushPull"
  user = aws_iam_user.deployer.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
        ]
        Resource = "arn:aws:ecr:ap-northeast-1:${var.aws_account_id}:repository/practice-terraform-rails"
      },
    ]
  })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_iam_user_policy_attachment" "account_access" {
  for_each = toset([
    "arn:aws:iam::aws:policy/IAMUserChangePassword",
    "arn:aws:iam::aws:policy/SignInLocalDevelopmentAccess",
  ])
  user       = aws_iam_user.deployer.name
  policy_arn = each.value
}

resource "aws_iam_user_policy" "secrets_manager" {
  name = "RailsXSecretsManager"
  user = aws_iam_user.deployer.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "secretsmanager:BatchGetSecretValue"
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = "ap-northeast-1" }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:CreateSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:RestoreSecret",
        ]
        Resource = "arn:aws:secretsmanager:ap-northeast-1:${var.aws_account_id}:secret:rails-x/production-??????"
      },
      {
        Effect   = "Allow"
        Action   = "secretsmanager:DeleteSecret"
        Resource = "arn:aws:secretsmanager:ap-northeast-1:${var.aws_account_id}:secret:rails-x/production-??????"
        Condition = {
          BoolIfExists = { "secretsmanager:ForceDeleteWithoutRecovery" = "false" }
        }
      },
    ]
  })

  lifecycle {
    create_before_destroy = true
  }
}
