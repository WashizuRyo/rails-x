require "rails_helper"

RSpec.describe DatabaseBackup do
  include ActiveSupport::Testing::TimeHelpers

  let(:s3) { instance_double(Aws::S3::Client, put_object: nil) }

  # Puts a fake pg_dump ahead of the real one.
  def with_pg_dump(script)
    original_path = ENV["PATH"]

    Dir.mktmpdir do |directory|
      path = File.join(directory, "pg_dump")
      File.write(path, "#!/bin/sh\n#{script}\n")
      File.chmod(0o755, path)
      ENV["PATH"] = "#{directory}:#{original_path}"
      yield
    ensure
      ENV["PATH"] = original_path
    end
  end

  it "uploads a restorable dump of the whole database" do
    uploaded = nil
    # The file is gone once create! returns, so read it during the upload.
    allow(s3).to receive(:put_object) { |params| uploaded = params[:body].read }

    result = DatabaseBackup.new(bucket: "backups", kind: "daily", s3:).create!

    contents, status = Open3.capture2("pg_restore", "--list", stdin_data: uploaded, binmode: true)
    expect(status).to be_success
    expect(contents).to include("TABLE DATA public users", "TABLE DATA public posts")
    expect(result.size).to eq(uploaded.bytesize)
  end

  it "names the backup after its kind and the time in UTC" do
    travel_to Time.utc(2027, 1, 1, 19, 0, 0)

    result = DatabaseBackup.new(bucket: "backups", kind: "daily", s3:).create!

    expect(result.key).to eq("daily/20270101T190000Z.dump")
    expect(s3).to have_received(:put_object).with(hash_including(bucket: "backups", key: "daily/20270101T190000Z.dump"))
  end

  it "uploads nothing when the dump fails" do
    database = ActiveRecord::Base.connection_db_config.configuration_hash.merge(database: "rails_x_missing")

    expect { DatabaseBackup.new(bucket: "backups", kind: "daily", s3:, database:).create! }
      .to raise_error(RuntimeError, /pg_dump/)
      .and output(/rails_x_missing/).to_stderr_from_any_process
    expect(s3).not_to have_received(:put_object)
  end

  it "uploads nothing when the end of the dump is missing" do
    pg_dump = Open3.capture2("which", "pg_dump").first.chomp

    # The list of contents is at the start, so it stays readable.
    with_pg_dump(%(#{pg_dump} "$@" | ruby -e 'print STDIN.binmode.read[0...-10]')) do
      expect { DatabaseBackup.new(bucket: "backups", kind: "daily", s3:).create! }
        .to raise_error(RuntimeError, /pg_restore/)
        .and output(/pg_restore/).to_stderr_from_any_process
    end
    expect(s3).not_to have_received(:put_object)
  end

  it "keeps no named file that would remain if the process were killed" do
    Dir.mktmpdir do |directory|
      log = File.join(directory, "log")
      # Lists the files that exist while the dump is being written.
      with_pg_dump("ls -A #{directory} > #{log}; exit 1") do
        allow(Dir).to receive(:tmpdir).and_return(directory)
        expect { DatabaseBackup.new(bucket: "backups", kind: "daily", s3:).create! }.to raise_error(RuntimeError, /pg_dump/)
      end

      expect(File.readlines(log, chomp: true)).to eq([ "log" ])
    end
  end

  it "keeps the password out of the command arguments" do
    database = { host: "db", port: 5432, username: "rails_x", password: "secret", database: "rails_x_production" }

    Dir.mktmpdir do |directory|
      log = File.join(directory, "log")
      with_pg_dump(%(echo "$PGHOST $PGPORT $PGUSER $PGPASSWORD $PGDATABASE" > #{log}; echo "$@" >> #{log}; exit 1)) do
        expect { DatabaseBackup.new(bucket: "backups", kind: "daily", s3:, database:).create! }.to raise_error(RuntimeError, /pg_dump/)
      end

      environment, arguments = File.readlines(log, chomp: true)
      expect(environment).to eq("db 5432 rails_x secret rails_x_production")
      expect(arguments).not_to include("secret")
    end
  end
end
