# frozen_string_literal: true

# Forks several processes that hit the same owner at the same instant on a
# file-backed SQLite database, the way Puma workers and jobs do in a fleet
# app, and prints the resulting rows as JSON. Run in its own process by
# test/tiered/concurrency_test.rb.
require 'bundler/setup'
require 'erb'
require 'json'
require 'tmpdir'
require 'active_record'
require 'active_support'
require 'active_support/core_ext'
require 'tiered'

PROCESSES = 6
ROUNDS = 8
DATABASE = File.join(Dir.mktmpdir, 'concurrency.sqlite3')

def connect
  ActiveRecord::Base.establish_connection(adapter: 'sqlite3', database: DATABASE, timeout: 10_000)
end

connect
ActiveRecord::Migration.verbose = false
template_context = Object.new
def template_context.uuid? = false
Dir[File.expand_path('../../lib/generators/tiered/install/templates/migrations/*.rb', __dir__)].each do |path|
  eval(ERB.new(File.read(path)).result(template_context.instance_eval { binding }), TOPLEVEL_BINDING, path) # rubocop:disable Security/Eval
  Object.const_get(File.basename(path, '.rb').camelize).migrate(:up)
end
ActiveRecord::Schema.define { create_table(:users) { |t| t.integer :items, default: 0 } }

class User < ActiveRecord::Base
  include Tiered::Concerns::HasPlan
end

Tiered.configure do |config|
  config.default_plan = :grace
  config.plan :grace do |plan|
    plan.quota :api_calls, to: 1, per: :month, type: :per_period
    plan.quota :items, to: 0, type: :persistent, scope: ->(user) { User.where(id: user.id).where('items > 0') }
    plan.after_quota_policy :grace_then_block
  end
end

owners = Array.new(ROUNDS) { User.create!(items: 1) }
ActiveRecord::Base.connection_pool.disconnect!

start_at = Time.now.to_f + 1
pids = Array.new(PROCESSES) do
  fork do
    connect
    owners.each_with_index do |owner, round|
      sleep([start_at + (round * 0.2) - Time.now.to_f, 0].max)
      Tiered::Services::ConsumptionTracker.track(owner, :api_calls)
      Tiered::Services::QuotaEnforcer.enforce(owner, :items)
    end
    exit!(0)
  rescue StandardError => e
    warn "#{e.class}: #{e.message}"
    exit!(1)
  end
end
failed = pids.count { |pid| !Process.wait2(pid).last.success? }

connect
puts JSON.generate(
  failed_processes: failed,
  usage_rows: Tiered::Models::Usage.count,
  total_used: Tiered::Models::Usage.sum(:used),
  quota_state_rows: Tiered::Models::QuotaState.count,
  expected_used: PROCESSES * ROUNDS,
  expected_rows: ROUNDS
)
