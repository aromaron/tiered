# frozen_string_literal: true

require 'test_helper'
require 'rails/generators/test_case'
require 'generators/tiered/upgrade/upgrade_generator'

module Tiered
  module Generators
    class UpgradeGeneratorTest < ::Rails::Generators::TestCase
      tests Tiered::Generators::UpgradeGenerator
      destination File.expand_path('../../../tmp/upgrade_generator_output', __dir__)

      setup :prepare_destination

      # benchybill's tables came from plan_pay migrations with other names.
      def test_writes_only_the_subscription_state_migration
        run_generator

        assert_migration 'db/migrate/add_subscription_state_to_tiered_assignments.rb' do |content|
          assert_match(/add_column :tiered_assignments, :status/, content)
        end
        assert_equal 1, Dir[File.join(destination_root, 'db/migrate/*.rb')].size
        assert_no_file 'config/initializers/tiered.rb'
      end
    end
  end
end
