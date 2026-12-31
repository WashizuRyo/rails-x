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
    task(daily: :environment) { save_backup.call("daily") }
  end
end
