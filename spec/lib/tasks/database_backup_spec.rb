require "rails_helper"
require "rake"
require "aws-sdk-cloudwatch"
require "aws-sdk-s3"

RSpec.describe "Database backup tasks" do
  let(:s3) { instance_double(Aws::S3::Client, put_object: nil) }
  let(:cloudwatch) { instance_double(Aws::CloudWatch::Client, put_metric_data: nil) }

  around do |example|
    original_bucket = ENV["DATABASE_BACKUP_BUCKET"]
    ENV["DATABASE_BACKUP_BUCKET"] = "backups"
    example.run
  ensure
    ENV["DATABASE_BACKUP_BUCKET"] = original_bucket
  end

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("db:backup")
    # Tasks cannot receive clients, so replace the ones they create.
    allow(Aws::S3::Client).to receive(:new).and_return(s3)
    allow(Aws::CloudWatch::Client).to receive(:new).and_return(cloudwatch)
  end

  def run_task(name)
    Rake::Task[name].reenable
    Rake::Task[name].invoke
  end

  it "saves and records a daily backup" do
    expect { run_task("db:backup:daily") }
      .to output(%r{\ASaved s3://backups/daily/\S+\.dump \(\d+ bytes\)\n\z}).to_stdout

    expect(s3).to have_received(:put_object).with(hash_including(bucket: "backups", key: start_with("daily/")))
    expect(cloudwatch).to have_received(:put_metric_data)
  end

  it "saves a manual backup without recording it" do
    expect { run_task("db:backup") }
      .to output(%r{\ASaved s3://backups/manual/\S+\.dump \(\d+ bytes\)\n\z}).to_stdout

    expect(s3).to have_received(:put_object).with(hash_including(bucket: "backups", key: start_with("manual/")))
    expect(cloudwatch).not_to have_received(:put_metric_data)
  end
end
