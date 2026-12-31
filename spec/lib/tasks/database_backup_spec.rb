require "rails_helper"
require "rake"

RSpec.describe "Database backup tasks" do
  let(:backup) { instance_double(DatabaseBackup) }
  let(:cloudwatch) { Aws::CloudWatch::Client.new(region: "ap-northeast-1", stub_responses: true) }
  let(:result) { DatabaseBackup::Result.new(key: "example.dump", size: 10) }

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("db:backup")
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("DATABASE_BACKUP_BUCKET").and_return("backups")
    metric = DatabaseBackupMetric.new(cloudwatch:)
    allow(DatabaseBackupMetric).to receive(:new).and_return(metric)
  end

  def run_task(name)
    Rake::Task[name].reenable
    Rake::Task[name].invoke
  end

  it "records a success after the daily backup is saved" do
    allow(DatabaseBackup).to receive(:new).with(bucket: "backups", kind: "daily").and_return(backup)
    allow(backup).to receive(:create!) do
      expect(cloudwatch.api_requests).to be_empty
      result
    end

    expect { run_task("db:backup:daily") }.to output("Saved s3://backups/example.dump (10 bytes)\n").to_stdout

    request = cloudwatch.api_requests.sole
    expect(request[:operation_name]).to eq(:put_metric_data)
    expect(request[:params]).to eq(
      namespace: "RailsX/DatabaseBackup",
      metric_data: [ { metric_name: "DailyBackupSucceeded", value: 1, unit: "Count" } ]
    )
  end

  it "records nothing when the daily backup fails" do
    allow(DatabaseBackup).to receive(:new).and_return(backup)
    allow(backup).to receive(:create!).and_raise("pg_dump failed")

    expect { run_task("db:backup:daily") }.to raise_error("pg_dump failed")
    expect(cloudwatch.api_requests).to be_empty
  end

  it "records nothing for a manual backup" do
    allow(DatabaseBackup).to receive(:new).with(bucket: "backups", kind: "manual").and_return(backup)
    allow(backup).to receive(:create!).and_return(result)

    expect { run_task("db:backup") }.to output(/Saved/).to_stdout
    expect(cloudwatch.api_requests).to be_empty
  end
end
