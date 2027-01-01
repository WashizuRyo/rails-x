require "rails_helper"
require "aws-sdk-cloudwatch"
require "aws-sdk-s3"

RSpec.describe DailyDatabaseBackup do
  let(:s3) { instance_double(Aws::S3::Client, put_object: nil) }
  let(:cloudwatch) { instance_double(Aws::CloudWatch::Client, put_metric_data: nil) }

  it "records a success when the backup is saved" do
    daily_backup = DailyDatabaseBackup.new(
      backup: DatabaseBackup.new(bucket: "backups", kind: "daily", s3:),
      metric: DatabaseBackupMetric.new(cloudwatch:)
    )

    daily_backup.run

    expect(s3).to have_received(:put_object).once
    # The alarm in terraform/backup/monitoring.tf watches this namespace and name.
    expect(cloudwatch).to have_received(:put_metric_data).once.with(
      namespace: "RailsX/DatabaseBackup",
      metric_data: [ { metric_name: "DailyBackupSucceeded", value: 1, unit: "Count" } ]
    )
  end

  it "records nothing when the backup cannot be saved" do
    allow(s3).to receive(:put_object).and_raise(Aws::S3::Errors::AccessDenied.new(nil, "Access Denied"))
    daily_backup = DailyDatabaseBackup.new(
      backup: DatabaseBackup.new(bucket: "backups", kind: "daily", s3:),
      metric: DatabaseBackupMetric.new(cloudwatch:)
    )

    expect { daily_backup.run }.to raise_error(Aws::S3::Errors::AccessDenied)
    expect(cloudwatch).not_to have_received(:put_metric_data)
  end
end
