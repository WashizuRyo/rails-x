# The bucket and the alarm are managed in backup/, which GitHub Actions cannot apply.
resource "aws_iam_role_policy" "rails_add_db_backups" {
  name = "add-db-backups-to-s3"
  role = aws_iam_role.rails.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      # Reading and deleting stay forbidden so that a compromised instance cannot leak or delete past backups.
      # It can still overwrite them, but the bucket keeps the overwritten versions for 7 days.
      Effect   = "Allow"
      Action   = "s3:PutObject"
      Resource = "arn:aws:s3:::rails-x-db-backups-${var.aws_account_id}/*"
    }]
  })
}

resource "aws_iam_role_policy" "rails_record_db_backups" {
  name = "record-db-backups-in-cloudwatch"
  role = aws_iam_role.rails.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      # PutMetricData does not support resource ARNs, so limit it by namespace.
      Effect    = "Allow"
      Action    = "cloudwatch:PutMetricData"
      Resource  = "*"
      Condition = { StringEquals = { "cloudwatch:namespace" = "RailsX/DatabaseBackup" } }
    }]
  })
}
