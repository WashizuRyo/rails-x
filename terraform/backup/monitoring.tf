# Email addresses are subscribed by hand, because this repository and its plans are public.
resource "aws_sns_topic" "backup_alerts" {
  name = "rails-x-db-backup-alerts"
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
