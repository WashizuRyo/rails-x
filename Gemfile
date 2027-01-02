source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "main"
gem "rails", "~> 8.1.4"
# Use PostgreSQL as the database for Active Record
gem "pg", "~> 1.7"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Use Redis adapter to run Action Cable in production
# gem "redis", ">= 4.0.1"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

group :development, :test do
  # Use RSpec for Rails tests
  gem "rspec-rails", "~> 8.1"

  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
  # Check Ruby code embedded in ERB templates with RuboCop
  gem "rubocop-erb", "~> 0.11", require: false
  gem "rubocop-rspec", require: false
end

group :development do
  # Preview sent emails in the browser instead of delivering them
  gem "letter_opener_web", "~> 3.0"

  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
end

gem "devise", "~> 5.0"

# Japanese texts for Rails, such as input errors
gem "rails-i18n", "~> 8.1"
# Japanese texts for Devise, such as sign-in messages
gem "devise-i18n", "~> 1.16"

# Send emails with Amazon SES
gem "aws-actionmailer-ses", "~> 1.2"

# Save database backups to Amazon S3
gem "aws-sdk-s3", "~> 1", require: false
# Record successful daily backups in Amazon CloudWatch
gem "aws-sdk-cloudwatch", "~> 1", require: false
