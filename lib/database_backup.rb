require "aws-sdk-s3"
require "tempfile"

# Saves a dump of the whole database to S3.
class DatabaseBackup
  Result = Data.define(:key, :size)

  # The kind separates manual and daily backups in the bucket.
  def initialize(bucket:, kind: "manual", s3: default_s3_client, database: ActiveRecord::Base.connection_db_config.configuration_hash)
    @bucket = bucket
    @kind = kind
    @s3 = s3
    @database = database
  end

  # Raises if any step fails. An unreadable dump never reaches S3.
  def create!
    key = "#{@kind}/#{Time.now.utc.strftime("%Y%m%dT%H%M%SZ")}.dump"

    Tempfile.create([ "database", ".dump" ], binmode: true) do |file|
      # Only the open file remains, so the dump disappears even if this process is killed.
      File.unlink(file.path)
      dump_to(file)
      verify(file)
      file.rewind
      @s3.put_object(bucket: @bucket, key:, body: file)

      Result.new(key:, size: file.size)
    end
  end

  private

  def default_s3_client
    # The instance can only reach the internet over IPv6.
    Aws::S3::Client.new(region: "ap-northeast-1", use_dualstack_endpoint: true)
  end

  def dump_to(file)
    system(connection_env, "pg_dump", "--format=custom", "--no-password", out: file, exception: true)
  end

  # Listing the contents would miss damaged rows, so convert the whole dump to SQL and discard it.
  def verify(file)
    file.rewind
    system("pg_restore", "--file=/dev/null", in: file, exception: true)
  end

  # Arguments are visible in the process list, so pass the password through the environment.
  def connection_env
    {
      "PGHOST" => @database[:host],
      "PGPORT" => @database[:port]&.to_s,
      "PGUSER" => @database[:username],
      "PGPASSWORD" => @database[:password],
      "PGDATABASE" => @database[:database]
    }.compact
  end
end
