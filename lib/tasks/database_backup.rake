namespace :db do
  save_backup = ->(kind) do
    bucket = ENV.fetch("DATABASE_BACKUP_BUCKET")
    backup = DatabaseBackup.new(bucket:, kind:).create!

    puts "Saved s3://#{bucket}/#{backup.key} (#{backup.size} bytes)"
  end

  desc "Save a dump of the whole database to S3"
  task(backup: :environment) { save_backup.call("manual") }

  namespace :backup do
    desc "Save the scheduled daily dump of the whole database to S3"
    task daily: :environment do
      save_backup.call("daily")
      # An alarm emails us when this record stops, so send it only after the backup is in S3.
      DatabaseBackupMetric.new.record_daily_success
    end
  end
end
