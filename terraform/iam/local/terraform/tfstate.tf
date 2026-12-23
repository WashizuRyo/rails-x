locals {
  state_bucket_arn = "arn:aws:s3:::rails-x-tfstate-${var.aws_account_id}"

  state_keys_by_role = {
    (aws_iam_role.terraform.name) = [
      "rails-x/terraform.tfstate",
      "rails-x/bootstrap/terraform.tfstate",
    ]
  }
}

resource "aws_iam_role_policy" "state" {
  for_each = local.state_keys_by_role

  name = "RailsXTerraformState"
  role = each.key

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # S3 requires bucket listing to return 404 for a state file that does not exist yet.
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.state_bucket_arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = [for key in each.value : "${local.state_bucket_arn}/${key}"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = [for key in each.value : "${local.state_bucket_arn}/${key}.tflock"]
      },
    ]
  })
}
