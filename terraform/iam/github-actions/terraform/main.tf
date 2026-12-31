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
  region              = local.region
  allowed_account_ids = [var.aws_account_id]
}

locals {
  region           = "ap-northeast-1"
  github_oidc_host = "token.actions.githubusercontent.com"
  # GitHub's immutable subject includes the repository owner and repository IDs.
  github_subject   = "repo:WashizuRyo@124658697/rails-x@1396953156"
  state_bucket_arn = "arn:aws:s3:::rails-x-tfstate-${var.aws_account_id}"

  terraform_state_arns = [
    "${local.state_bucket_arn}/rails-x/terraform.tfstate",
    "${local.state_bucket_arn}/rails-x/bootstrap/terraform.tfstate",
  ]

  terraform_role_subjects = {
    # Pull requests can run unreviewed code, so this role must stay read-only.
    plan = [
      "${local.github_subject}:pull_request",
      "${local.github_subject}:ref:refs/heads/main",
    ]
    # The terraform environment requires approval and only accepts main.
    apply = ["${local.github_subject}:environment:terraform"]
  }
}

resource "aws_iam_role" "github_terraform" {
  for_each = local.terraform_role_subjects

  name        = "rails-x-github-terraform-${each.key}"
  description = "Rails X Terraform ${each.key} from GitHub Actions"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = "arn:aws:iam::${var.aws_account_id}:oidc-provider/${local.github_oidc_host}"
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.github_oidc_host}:aud" = "sts.amazonaws.com"
          "${local.github_oidc_host}:sub" = each.value
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "terraform_plan" {
  name = "RailsXTerraformPlan"
  role = aws_iam_role.github_terraform["plan"].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = ["ec2:Describe*", "ec2:GetManagedPrefixListEntries"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.region } }
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:DescribeImages",
          "ecr:DescribeRepositories",
          "ecr:GetLifecyclePolicy",
          "ecr:ListTagsForResource",
        ]
        Resource = "arn:aws:ecr:${local.region}:${var.aws_account_id}:repository/practice-terraform-rails"
      },
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListAttachedRolePolicies",
          "iam:ListRolePolicies",
          "iam:ListRoleTags",
        ]
        Resource = "arn:aws:iam::${var.aws_account_id}:role/rails-x-ec2"
      },
      {
        Effect   = "Allow"
        Action   = ["iam:GetInstanceProfile", "iam:ListInstanceProfileTags"]
        Resource = "arn:aws:iam::${var.aws_account_id}:instance-profile/rails-x-ec2"
      },
      {
        Effect   = "Allow"
        Action   = ["cloudfront:ListCachePolicies", "cloudfront:ListOriginRequestPolicies"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "cloudfront:GetCachePolicy",
          "cloudfront:GetDistribution",
          "cloudfront:GetOriginRequestPolicy",
          "cloudfront:GetVpcOrigin",
          "cloudfront:ListTagsForResource",
        ]
        Resource = "arn:aws:cloudfront::${var.aws_account_id}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["ses:GetEmailIdentity", "ses:ListTagsForResource"]
        Resource = "arn:aws:ses:${local.region}:${var.aws_account_id}:identity/rails-x.washizu.link"
      },
      {
        Effect   = "Allow"
        Action   = ["route53:ListHostedZones", "route53:ListHostedZonesByName"]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "route53:GetHostedZone",
          "route53:ListResourceRecordSets",
          "route53:ListTagsForResource",
        ]
        Resource = "arn:aws:route53:::hostedzone/*"
      },
      {
        Effect   = "Allow"
        Action   = ["acm:DescribeCertificate", "acm:ListTagsForCertificate"]
        Resource = "arn:aws:acm:us-east-1:${var.aws_account_id}:certificate/*"
      },
      {
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.state_bucket_arn
      },
      {
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = local.terraform_state_arns
      },
    ]
  })
}

module "terraform_apply_policy" {
  source = "../../modules/terraform-apply-policy"

  aws_account_id = var.aws_account_id
}

resource "aws_iam_role_policy" "terraform_apply" {
  name   = "RailsXInfrastructure"
  role   = aws_iam_role.github_terraform["apply"].name
  policy = module.terraform_apply_policy.json
}

resource "aws_iam_role_policy" "terraform_apply_state" {
  name = "RailsXTerraformState"
  role = aws_iam_role.github_terraform["apply"].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.state_bucket_arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = local.terraform_state_arns
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = [for arn in local.terraform_state_arns : "${arn}.tflock"]
      },
    ]
  })
}
