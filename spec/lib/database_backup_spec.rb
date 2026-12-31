require "rails_helper"

RSpec.describe DatabaseBackup do
  let(:s3) { Aws::S3::Client.new(region: "ap-northeast-1", stub_responses: true) }
  let(:uploads) { [] }
  let(:temporary_directory) { Dir.mktmpdir }

  before do
    s3.stub_responses(:put_object, ->(context) {
      uploads << context.params.merge(body: context.params[:body].read)
      {}
    })
    allow(Dir).to receive(:tmpdir).and_return(temporary_directory)
  end

  after { FileUtils.remove_entry(temporary_directory) }

  # Puts a fake pg_dump ahead of the real one.
  def with_pg_dump(script)
    Dir.mktmpdir(nil, "/tmp") do |directory|
      path = File.join(directory, "pg_dump")
      File.write(path, "#!/bin/sh\n#{script}\n")
      File.chmod(0o755, path)
      original_path = ENV["PATH"]
      ENV["PATH"] = "#{directory}:#{original_path}"
      yield
    ensure
      ENV["PATH"] = original_path
    end
  end

  it "uploads a custom-format dump of the whole database" do
    result = DatabaseBackup.new(bucket: "backups", s3:).create!

    upload = uploads.sole
    expect(upload).to include(bucket: "backups", key: result.key)
    expect(result.key).to match(%r{\Amanual/\d{8}T\d{6}Z\.dump\z})
    expect(result.size).to eq(upload[:body].bytesize)

    contents, status = Open3.capture2("pg_restore", "--list", stdin_data: upload[:body], binmode: true)
    expect(status).to be_success
    expect(contents).to include("TABLE DATA public users", "TABLE DATA public posts")
    expect(Dir.children(temporary_directory)).to be_empty
  end

  it "stores daily backups separately from manual ones" do
    result = DatabaseBackup.new(bucket: "backups", kind: "daily", s3:).create!

    expect(result.key).to start_with("daily/")
    expect(uploads.sole).to include(key: result.key)
  end

  it "uploads nothing when the dump fails" do
    database = ActiveRecord::Base.connection_db_config.configuration_hash.merge(database: "rails_x_missing")

    expect { DatabaseBackup.new(bucket: "backups", s3:, database:).create! }
      .to raise_error(RuntimeError, /pg_dump/)
      .and output(/rails_x_missing/).to_stderr_from_any_process
    expect(uploads).to be_empty
    expect(Dir.children(temporary_directory)).to be_empty
  end

  it "uploads nothing when the dump is unreadable" do
    with_pg_dump("echo broken") do
      expect { DatabaseBackup.new(bucket: "backups", s3:).create! }
        .to raise_error(RuntimeError, /pg_restore/)
        .and output(/pg_restore/).to_stderr_from_any_process
    end
    expect(uploads).to be_empty
    expect(Dir.children(temporary_directory)).to be_empty
  end

  it "keeps no named file that would remain if the process were killed" do
    log = File.join(temporary_directory, "log")

    with_pg_dump("ls -A #{temporary_directory} > #{log}; exit 1") do
      expect { DatabaseBackup.new(bucket: "backups", s3:).create! }.to raise_error(RuntimeError, /pg_dump/)
    end

    expect(File.readlines(log, chomp: true)).to eq([ "log" ])
  end

  it "fails when the upload fails" do
    s3.stub_responses(:put_object, "AccessDenied")

    expect { DatabaseBackup.new(bucket: "backups", s3:).create! }.to raise_error(Aws::S3::Errors::AccessDenied)
    expect(Dir.children(temporary_directory)).to be_empty
  end

  it "keeps the password out of the command arguments" do
    database = { host: "db", port: 5432, username: "rails_x", password: "secret", database: "rails_x_production" }
    log = File.join(temporary_directory, "log")

    with_pg_dump(%(echo "$PGHOST $PGPORT $PGUSER $PGPASSWORD $PGDATABASE" > #{log}; echo "$@" >> #{log}; exit 1)) do
      expect { DatabaseBackup.new(bucket: "backups", s3:, database:).create! }.to raise_error(RuntimeError)
    end

    environment, arguments = File.readlines(log, chomp: true)
    expect(environment).to eq("db 5432 rails_x secret rails_x_production")
    expect(arguments).not_to include("secret")
  end
end
