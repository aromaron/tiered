# frozen_string_literal: true

require 'erb'

# Builds the gem's tables from the install generator's own migration
# templates, in the order the generator writes them, so tests run against
# the schema host apps get.
module InstallMigrations
  NAMES = %w[
    create_tiered_assignments create_tiered_quota_states create_tiered_usages
    add_subscription_state_to_tiered_assignments
  ].freeze

  def self.run
    ActiveRecord::Migration.verbose = false
    context = Object.new
    def context.uuid? = false

    NAMES.each do |name|
      path = File.expand_path("../../lib/generators/tiered/install/templates/migrations/#{name}.rb", __dir__)
      eval(ERB.new(File.read(path)).result(context.instance_eval { binding }), TOPLEVEL_BINDING, path) # rubocop:disable Security/Eval
      Object.const_get(name.camelize).migrate(:up)
    end
  end
end
