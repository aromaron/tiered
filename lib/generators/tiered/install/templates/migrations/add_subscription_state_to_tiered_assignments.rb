# frozen_string_literal: true

class AddSubscriptionStateToTieredAssignments < ActiveRecord::Migration[<%= ActiveRecord::Migration.current_version %>]
  def change
    add_column :tiered_assignments, :status, :string, null: false, default: "active"
    add_column :tiered_assignments, :trial_ends_at, :datetime
    add_column :tiered_assignments, :billing_anchor_at, :datetime
    add_column :tiered_assignments, :requested_plan_key, :string
    add_column :tiered_assignments, :plan_requested_at, :datetime

    add_index :tiered_assignments, %i[status trial_ends_at], name: "idx_tiered_assignments_on_status_and_trial_end"
  end
end
