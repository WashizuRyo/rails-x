variable "aws_account_id" {
  type        = string
  description = "AWS account that hosts Rails X."
}

locals {
  region           = "ap-northeast-1"
  ec2_role_arn     = "arn:aws:iam::${var.aws_account_id}:role/rails-x-ec2"
  ec2_profile_arn  = "arn:aws:iam::${var.aws_account_id}:instance-profile/rails-x-ec2"
  ecr_repo_arn     = "arn:aws:ecr:${local.region}:${var.aws_account_id}:repository/practice-terraform-rails"
  ssm_policy_arn   = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  ec2_boundary_arn = "arn:aws:iam::${var.aws_account_id}:policy/rails-x-ec2-boundary"

  app_domain        = "rails-x.washizu.link"
  mail_identity_arn = "arn:aws:ses:${local.region}:${var.aws_account_id}:identity/${local.app_domain}"

  cloudfront_service_role_arn = "arn:aws:iam::${var.aws_account_id}:role/aws-service-role/vpcorigin.cloudfront.amazonaws.com/AWSServiceRoleForCloudFrontVPCOrigin"
}

# Shared by the local and GitHub Actions roles that apply the Rails infrastructure and ECR configurations.
output "json" {
  value = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ecr:CreateRepository",
          "ecr:DeleteLifecyclePolicy",
          "ecr:DeleteRepository",
          "ecr:DescribeImages",
          "ecr:DescribeRepositories",
          "ecr:GetLifecyclePolicy",
          "ecr:ListTagsForResource",
          "ecr:PutImageTagMutability",
          "ecr:PutLifecyclePolicy",
          "ecr:TagResource",
          "ecr:UntagResource",
        ]
        Resource = local.ecr_repo_arn
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:Describe*",
          "ec2:GetManagedPrefixListEntries",
          "ec2:GetSecurityGroupsForVpc",
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.region } }
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:AssociateRouteTable",
          "ec2:AssociateSubnetCidrBlock",
          "ec2:AssociateVpcCidrBlock",
          "ec2:AttachInternetGateway",
          "ec2:AuthorizeSecurityGroupEgress",
          "ec2:AuthorizeSecurityGroupIngress",
          "ec2:CreateEgressOnlyInternetGateway",
          "ec2:CreateInternetGateway",
          "ec2:CreateRoute",
          "ec2:CreateRouteTable",
          "ec2:CreateSecurityGroup",
          "ec2:CreateSubnet",
          "ec2:CreateTags",
          "ec2:CreateVpc",
          "ec2:DeleteEgressOnlyInternetGateway",
          "ec2:DeleteInternetGateway",
          "ec2:DeleteKeyPair",
          "ec2:DeleteRoute",
          "ec2:DeleteRouteTable",
          "ec2:DeleteSecurityGroup",
          "ec2:DeleteSubnet",
          "ec2:DeleteTags",
          "ec2:DeleteVpc",
          "ec2:DetachInternetGateway",
          "ec2:DisassociateRouteTable",
          "ec2:DisassociateSubnetCidrBlock",
          "ec2:DisassociateVpcCidrBlock",
          "ec2:ImportKeyPair",
          "ec2:ModifyInstanceAttribute",
          "ec2:ModifyInstanceMetadataOptions",
          "ec2:ModifyInstanceCreditSpecification",
          "ec2:ModifySecurityGroupRules",
          "ec2:ModifySubnetAttribute",
          "ec2:ModifyVolume",
          "ec2:ModifyVpcAttribute",
          "ec2:ReplaceRoute",
          "ec2:ReplaceRouteTableAssociation",
          "ec2:RevokeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress",
          "ec2:RunInstances",
          "ec2:StartInstances",
          "ec2:StopInstances",
          "ec2:TerminateInstances",
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.region } }
      },
      {
        Effect = "Allow"
        Action = [
          "iam:DeleteRole",
          "iam:DeleteRolePolicy",
          "iam:GetRole",
          "iam:GetRolePolicy",
          "iam:ListAttachedRolePolicies",
          "iam:ListInstanceProfilesForRole",
          "iam:ListRolePolicies",
          "iam:ListRoleTags",
          "iam:PutRolePolicy",
          "iam:TagRole",
          "iam:UntagRole",
          "iam:UpdateAssumeRolePolicy",
          "iam:UpdateRole",
        ]
        Resource = local.ec2_role_arn
      },
      {
        Effect    = "Allow"
        Action    = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
        Resource  = local.ec2_role_arn
        Condition = { ArnEquals = { "iam:PermissionsBoundary" = local.ec2_boundary_arn } }
      },
      {
        Effect    = "Allow"
        Action    = ["iam:AttachRolePolicy", "iam:DetachRolePolicy"]
        Resource  = local.ec2_role_arn
        Condition = { ArnEquals = { "iam:PolicyARN" = local.ssm_policy_arn } }
      },
      {
        Effect = "Allow"
        Action = [
          "iam:AddRoleToInstanceProfile",
          "iam:CreateInstanceProfile",
          "iam:DeleteInstanceProfile",
          "iam:GetInstanceProfile",
          "iam:ListInstanceProfileTags",
          "iam:RemoveRoleFromInstanceProfile",
          "iam:TagInstanceProfile",
          "iam:UntagInstanceProfile",
        ]
        Resource = local.ec2_profile_arn
      },
      {
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = local.ec2_role_arn
        Condition = { StringEquals = { "iam:PassedToService" = "ec2.amazonaws.com" } }
      },
      {
        Effect = "Allow"
        Action = [
          "cloudfront:CreateDistribution",
          "cloudfront:CreateVpcOrigin",
          "cloudfront:ListCachePolicies",
          "cloudfront:ListOriginRequestPolicies",
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "cloudfront:DeleteDistribution",
          "cloudfront:DeleteVpcOrigin",
          "cloudfront:GetCachePolicy",
          "cloudfront:GetDistribution",
          "cloudfront:GetDistributionConfig",
          "cloudfront:GetOriginRequestPolicy",
          "cloudfront:GetVpcOrigin",
          "cloudfront:ListTagsForResource",
          "cloudfront:TagResource",
          "cloudfront:UntagResource",
          "cloudfront:UpdateDistribution",
          "cloudfront:UpdateVpcOrigin",
        ]
        Resource = "arn:aws:cloudfront::${var.aws_account_id}:*"
      },
      {
        # CloudFront creates this role together with the first VPC origin.
        Effect    = "Allow"
        Action    = "iam:CreateServiceLinkedRole"
        Resource  = local.cloudfront_service_role_arn
        Condition = { StringEquals = { "iam:AWSServiceName" = "vpcorigin.cloudfront.amazonaws.com" } }
      },
      {
        Effect = "Allow"
        Action = [
          "ses:CreateEmailIdentity",
          "ses:DeleteEmailIdentity",
          "ses:GetEmailIdentity",
          "ses:ListTagsForResource",
          "ses:PutEmailIdentityDkimSigningAttributes",
          "ses:PutEmailIdentityMailFromAttributes",
          "ses:TagResource",
          "ses:UntagResource",
        ]
        Resource = local.mail_identity_arn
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
        Action   = "route53:GetChange"
        Resource = "arn:aws:route53:::change/*"
      },
      {
        # Only records for the Rails X subdomain, not the rest of the domain.
        Effect   = "Allow"
        Action   = "route53:ChangeResourceRecordSets"
        Resource = "arn:aws:route53:::hostedzone/*"
        Condition = {
          "ForAllValues:StringLike" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = [
              local.app_domain,
              "*.${local.app_domain}",
            ]
          }
          # ForAllValues also matches when the key is missing.
          Null = { "route53:ChangeResourceRecordSetsNormalizedRecordNames" = "false" }
        }
      },
      {
        # CloudFront only uses certificates from us-east-1.
        Effect   = "Allow"
        Action   = "acm:RequestCertificate"
        Resource = "*"
        Condition = {
          StringEquals                = { "aws:RequestedRegion" = "us-east-1" }
          "ForAllValues:StringEquals" = { "acm:DomainNames" = [local.app_domain] }
          Null                        = { "acm:DomainNames" = "false" }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "acm:AddTagsToCertificate",
          "acm:DeleteCertificate",
          "acm:DescribeCertificate",
          "acm:ListTagsForCertificate",
          "acm:RemoveTagsFromCertificate",
        ]
        Resource = "arn:aws:acm:us-east-1:${var.aws_account_id}:certificate/*"
      },
    ]
  })
}
