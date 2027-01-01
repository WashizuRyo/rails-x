# Saves the scheduled daily backup and records its success.
class DailyDatabaseBackup
  def initialize(backup:, metric:)
    @backup = backup
    @metric = metric
  end

  def run
    result = @backup.create!
    # An alarm emails us when this record stops, so send it only after the backup is in S3.
    @metric.record_daily_success
    result
  end
end
