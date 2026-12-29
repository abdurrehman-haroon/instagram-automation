require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module IgScheduler
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    config.active_job.queue_adapter = :sidekiq
    config.active_record.schema_format = :sql
    # Active Storage only keeps copies of chat photos and voice notes, shown as they are. It makes no image variants; without this, Rails
    # warns on every boot that the image_processing gem is missing. ChatMediaController serves them behind the login,
    # so Active Storage's own links, which work for anybody, are off.
    config.active_storage.variant_processor = :disabled
    config.active_storage.analyzers = []
    config.active_storage.draw_routes = false

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])
    config.autoload_paths << Rails.root.join("app/presenters")
    config.eager_load_paths << Rails.root.join("app/presenters")

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
