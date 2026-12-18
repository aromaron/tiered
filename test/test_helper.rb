# frozen_string_literal: true

require 'simplecov'
SimpleCov.start

$LOAD_PATH.unshift File.expand_path('../lib', __dir__)

require 'bundler/setup'
require 'minitest/autorun'
require 'rails'
require 'active_record'
require 'active_support'
require 'tiered'
require 'erb'

# Unit tests boot no app, so load the gem's locale files the way the engine does.
I18n.load_path += Dir[File.expand_path('../config/locales/*.yml', __dir__)]
I18n.available_locales = %i[en es-MX]
I18n.enforce_available_locales = true

# Load test support
require_relative 'support/test_configuration_helper'

# Set up a test database
ActiveRecord::Base.establish_connection(
  adapter: 'sqlite3',
  database: ':memory:'
)

# Build the gem's tables from the install generator's own migration templates,
# so the tests run against the schema host apps get.
ActiveRecord::Migration.verbose = false
template_context = Object.new
def template_context.uuid? = false
Dir[File.expand_path('../lib/generators/tiered/install/templates/migrations/*.rb', __dir__)].each do |path|
  source = ERB.new(File.read(path)).result(template_context.instance_eval { binding })
  eval(source, TOPLEVEL_BINDING, path) # rubocop:disable Security/Eval
  Object.const_get(File.basename(path, '.rb').camelize).migrate(:up)
end

ActiveRecord::Schema.define do
  # Test model for plan owners
  create_table :users, force: true do |t|
    t.string :name
    t.timestamps
  end

  # Test model for quota-limited resources
  create_table :households, force: true do |t|
    t.references :user, null: false
    t.string :name
    t.timestamps
  end

  # An account with members as the plan owner (HSE-4), with STI subclasses
  create_table :accounts, force: true do |t|
    t.string :type
    t.string :name
    t.timestamps
  end

  create_table :members, force: true do |t|
    t.references :account, null: false
    t.string :name
    t.timestamps
  end
end

# Test models
class User < ActiveRecord::Base
  include Tiered::Concerns::HasPlan

  has_many :households, dependent: :destroy
end

class Household < ActiveRecord::Base
  belongs_to :user

  include Tiered::Concerns::QuotaLimited

  quota_limited_by :households,
                   plan_owner: :user,
                   error_after_quota: ->(_household) { 'Household limit exceeded' }
end

class Account < ActiveRecord::Base
  include Tiered::Concerns::HasPlan

  has_many :members, dependent: :destroy
end

class Organization < Account; end

class Member < ActiveRecord::Base
  belongs_to :account

  include Tiered::Concerns::QuotaLimited

  quota_limited_by :members, plan_owner: :account
end

# Extend Minitest::Test with test helpers
module Minitest
  class Test
    include TestConfigurationHelper
  end
end
