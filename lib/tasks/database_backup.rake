namespace :db do
  desc "Save a dump of the whole database to S3"
  task backup: :environment do
    bucket = ENV.fetch("DATABASE_BACKUP_BUCKET")
    backup = DatabaseBackup.new(bucket:).create!

    puts "Saved s3://#{bucket}/#{backup.key} (#{backup.size} bytes)"
  end
end
