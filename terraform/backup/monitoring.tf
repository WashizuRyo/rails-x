# This repository is public, so pass the address when applying instead of writing it here.
# Without a default, forgetting it stops the apply instead of removing the subscription.
variable "alert_email" {
  type        = string
  description = "Email address that receives the backup alerts."
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+$", var.alert_email))
    error_message = "Set alert_email to an email address."
  }
}

resource "aws_sns_topic" "backup_alerts" {
  name = "rails-x-db-backup-alerts"
}

# AWS sends no alerts until the recipient opens the link in its confirmation email.
resource "aws_sns_topic_subscription" "backup_alerts_email" {
  topic_arn = aws_sns_topic.backup_alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# Catches a stopped server or a missing schedule as well as a failed backup.
resource "aws_cloudwatch_metric_alarm" "daily_backup_missing" {
  alarm_name        = "rails-x-db-daily-backup-missing"
  alarm_description = "No daily database backup has succeeded for about 26 hours. See the README of rails-x."

  # The app and the EC2 role also use this namespace.
  namespace           = "RailsX/DatabaseBackup"
  metric_name         = "DailyBackupSucceeded"
  statistic           = "Sum"
  comparison_operator = "LessThanThreshold"
  threshold           = 1

  # A single success within the window keeps the alarm off.
  period              = 3600
  evaluation_periods  = 26
  datapoints_to_alarm = 26
  treat_missing_data  = "breaching"

  alarm_actions = [aws_sns_topic.backup_alerts.arn]
  ok_actions    = [aws_sns_topic.backup_alerts.arn]
}

output "backup_alerts_topic_arn" {
  value = aws_sns_topic.backup_alerts.arn
}
