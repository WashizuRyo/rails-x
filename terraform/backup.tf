# The bucket itself is managed in backup/, which GitHub Actions cannot apply.
resource "aws_iam_role_policy" "rails_add_db_backups" {
  name = "add-db-backups-to-s3"
  role = aws_iam_role.rails.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      # Reading and deleting stay forbidden so that a compromised instance cannot leak or delete past backups.
      # It can still overwrite them, but the bucket keeps the overwritten versions for 30 days.
      Effect   = "Allow"
      Action   = "s3:PutObject"
      Resource = "arn:aws:s3:::rails-x-db-backups-${var.aws_account_id}/*"
    }]
  })
}
