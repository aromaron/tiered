# frozen_string_literal: true

require 'rails/generators'
require 'rails/generators/active_record'

module Tiered
  module Generators
    # For an app installed before 0.4: writes only the migrations added since,
    # whatever its earlier migrations are named.
    class UpgradeGenerator < ::Rails::Generators::Base
      include ::ActiveRecord::Generators::Migration

      source_root File.expand_path('../install/templates', __dir__)

      desc 'Adds the migrations an app installed before tiered 0.4 is missing'

      def create_migrations
        migration_template 'migrations/add_subscription_state_to_tiered_assignments.rb',
                           'db/migrate/add_subscription_state_to_tiered_assignments.rb'
      end
    end
  end
end
