# frozen_string_literal: true

# Boots a minimal Rails app with tiered loaded and prints what the engine
# wired up, as JSON. Run in its own process by test/tiered/engine_test.rb so
# the boot doesn't leak into the other tests.
require 'bundler/setup'
require 'json'
require 'logger'
require 'tmpdir'
require 'rails'
require 'active_record/railtie'
require 'action_controller/railtie'
require 'action_view/railtie'
require 'tiered'

ENV['DATABASE_URL'] = 'sqlite3::memory:'

class BootedApp < Rails::Application
  config.root = Dir.mktmpdir
  config.eager_load = false
  config.logger = Logger.new(nil)
  config.secret_key_base = 'test'
end
Rails.application.initialize!

html = ActionController::Base.renderer.render(
  partial: 'tiered/quota_alert',
  locals: { css_class: 'tiered-quota-alert', severity: :blocked, message: 'Limit reached' }
)

puts JSON.generate(
  engine_defined: defined?(Tiered::Engine) == 'constant',
  helpers_in_views: ActionView::Base.include?(Tiered::Rails::ViewHelpers),
  partial_html: html,
  tiered_locale_files: I18n.load_path.map(&:to_s).grep(%r{tiered[^/]*/config/locales/}).map { File.basename(_1) }.sort
)
