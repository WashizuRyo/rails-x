require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

# Middleware is set up before Rails can load files in lib on its own.
require_relative "../lib/middleware/cloud_front_viewer_address"

module RailsX
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets middleware tasks])

    config.middleware.insert_after ActionDispatch::RemoteIp, CloudFrontViewerAddress

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.eager_load_paths << Rails.root.join("extras")

    # Show dates and times in Japan time. The database still stores them in UTC.
    config.time_zone = "Asia/Tokyo"

    # Show messages in Japanese. Keep English available for gems that ask for it.
    config.i18n.available_locales = %i[ja en]
    config.i18n.default_locale = :ja

    config.generators do |generators|
      generators.test_framework :rspec
      generators.system_tests = nil
    end
  end
end
