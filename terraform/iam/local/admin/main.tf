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

# Set the console password and MFA device in the AWS console to keep them out of the state.
resource "aws_iam_user" "admin" {
  name = "rails-x-admin"

  lifecycle {
    prevent_destroy = true
  }
}

# Attach this before granting administrator access.
resource "aws_iam_user_policy" "require_mfa" {
  name = "RailsXRequireMFA"
  user = aws_iam_user.admin.name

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

resource "aws_iam_user_policy_attachment" "administrator" {
  user       = aws_iam_user.admin.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"

  depends_on = [aws_iam_user_policy.require_mfa]

  lifecycle {
    prevent_destroy = true
  }
}
