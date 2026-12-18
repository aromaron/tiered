# frozen_string_literal: true

module Tiered
  module Models
    # The owner's plan and subscription state. One row per owner; an owner
    # without a row is on the default plan and active.
    class Assignment < ActiveRecord::Base
      self.table_name = 'tiered_assignments'

      belongs_to :plan_owner, polymorphic: true

      enum :status, Concerns::SubscriptionState::STATUSES.index_by(&:itself), prefix: true, validate: true

      validates :plan_key, presence: true
      validates :source, presence: true
      validates :plan_owner_type, presence: true
      validates :plan_owner_id, uniqueness: { scope: :plan_owner_type }

      scope :for_plan, ->(plan_key) { where(plan_key: plan_key) }
      scope :by_source, ->(source) { where(source: source) }
      scope :trials_over, ->(now = Time.current) { status_trialing.where(trial_ends_at: ..now) }

      # Trials that ran out and nobody chose a plan for become read-only.
      # Run it from a recurring job; read_only? doesn't wait for it.
      def self.expire_trials(now: Time.current)
        trials_over(now).find_each.count { |assignment| assignment.expire_trial(now: now) }
      end

      def trial_over?(now: Time.current)
        status_trialing? && trial_ends_at.present? && trial_ends_at <= now
      end

      # Read-only and suspended owners browse but change nothing. A trial past
      # its end counts already, before any job runs.
      def read_only?(now: Time.current)
        status_read_only? || status_suspended? || trial_over?(now: now)
      end

      def expire_trial(now: Time.current)
        trial_over?(now: now) && update!(status: :read_only)
      end
    end
  end
end
