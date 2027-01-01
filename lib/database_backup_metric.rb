require "aws-sdk-cloudwatch"

# Records successful daily backups for the alarm in terraform/backup/monitoring.tf.
class DatabaseBackupMetric
  def initialize(cloudwatch: default_cloudwatch_client)
    @cloudwatch = cloudwatch
  end

  def record_daily_success
    @cloudwatch.put_metric_data(
      namespace: "RailsX/DatabaseBackup",
      metric_data: [ { metric_name: "DailyBackupSucceeded", value: 1, unit: "Count" } ]
    )
  end

  private

  def default_cloudwatch_client
    # The instance can only reach the internet over IPv6.
    Aws::CloudWatch::Client.new(region: "ap-northeast-1", use_dualstack_endpoint: true)
  end
end
