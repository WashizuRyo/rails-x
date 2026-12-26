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
  name = "rails-x-kamal"
  path = "/"

  lifecycle {
    prevent_destroy = true
  }
}

# A managed policy, because the inline policies nearly fill the 2,048-character limit per user.
resource "aws_iam_policy" "require_mfa" {
  name        = "rails-x-kamal-require-mfa"
  description = "Denies everything except sign-in to rails-x-kamal without MFA."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      # BoolIfExists also denies long-term access keys, whose requests omit the MFA key.
      Effect    = "Deny"
      NotAction = "signin:*"
      Resource  = "*"
      Condition = { BoolIfExists = { "aws:MultiFactorAuthPresent" = "false" } }
    }]
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_user_policy_attachment" "require_mfa" {
  user       = aws_iam_user.deployer.name
  policy_arn = aws_iam_policy.require_mfa.arn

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


variable "ec2_instance_id" {
  type        = string
  description = "Rails EC2 instance that rails-x-kamal can connect to through Session Manager."
}

resource "aws_iam_user_policy" "session_manager" {
  name = "RailsXSessionManager"
  user = aws_iam_user.deployer.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "ssm:StartSession"
        Resource = [
          "arn:aws:ec2:ap-northeast-1:${var.aws_account_id}:instance/${var.ec2_instance_id}",
          "arn:aws:ssm:ap-northeast-1:${var.aws_account_id}:document/SSM-SessionManagerRunShell",
          "arn:aws:ssm:ap-northeast-1:*:document/AWS-StartSSHSession",
          "arn:aws:ssm:ap-northeast-1:*:document/AWS-StartPortForwardingSession",
        ]
      },
      {
        Effect    = "Allow"
        Action    = "ec2-instance-connect:SendSSHPublicKey"
        Resource  = "arn:aws:ec2:ap-northeast-1:${var.aws_account_id}:instance/${var.ec2_instance_id}"
        Condition = { StringEquals = { "ec2:osuser" = "ubuntu" } }
      },
      {
        Effect   = "Allow"
        Action   = "ssm:TerminateSession"
        Resource = "arn:aws:ssm:ap-northeast-1:${var.aws_account_id}:session/$${aws:username}-*"
      },
      {
        Effect   = "Allow"
        Action   = "ssmmessages:OpenDataChannel"
        Resource = "arn:aws:ssm:ap-northeast-1:${var.aws_account_id}:session/*"
        Condition = {
          StringEquals = { "ssm:resourceTag/aws:ssmmessages:session-id" = "$${aws:userid}" }
        }
      },
    ]
  })
}
