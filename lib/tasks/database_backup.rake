namespace :db do
  report = ->(bucket, backup) { puts "Saved s3://#{bucket}/#{backup.key} (#{backup.size} bytes)" }

  desc "Save a dump of the whole database to S3"
  task backup: :environment do
    bucket = ENV.fetch("DATABASE_BACKUP_BUCKET")
    report.call(bucket, DatabaseBackup.new(bucket:, kind: "manual").create!)
  end

  namespace :backup do
    desc "Save the scheduled daily dump of the whole database to S3"
    task daily: :environment do
      bucket = ENV.fetch("DATABASE_BACKUP_BUCKET")
      daily_backup = DailyDatabaseBackup.new(
        backup: DatabaseBackup.new(bucket:, kind: "daily"),
        metric: DatabaseBackupMetric.new
      )
      report.call(bucket, daily_backup.run)
    end
  end
end
