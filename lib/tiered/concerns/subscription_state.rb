# frozen_string_literal: true

module Tiered
  module Concerns
    # Subscription state on the plan owner: trialing, active, read-only or
    # suspended. Included by HasPlan. An owner without an assignment row is
    # active on the default plan.
    module SubscriptionState
      extend ActiveSupport::Concern

      STATUSES = %w[trialing active read_only suspended].freeze

      STATUSES.each do |status|
        define_method(:"subscription_#{status}?") { subscription_status == status.to_sym }
      end

      def subscription_status
        (tiered_assignment&.status || 'active').to_sym
      end

      def human_subscription_status
        Messages.status_name(subscription_status)
      end

      def trial_ends_at
        tiered_assignment&.trial_ends_at
      end

      def requested_plan
        key = tiered_assignment&.requested_plan_key
        PlanRegistry.find(key) if key
      end

      def plan_requested_at
        tiered_assignment&.plan_requested_at
      end

      def billing_anchor_at
        tiered_assignment&.billing_anchor_at
      end

      # A running trial with a known end, for a trial screen or banner.
      def on_trial?(now: Time.current)
        subscription_trialing? && trial_ends_at.present? && !trial_over?(now: now)
      end

      def trial_over?(now: Time.current)
        tiered_assignment&.trial_over?(now: now) || false
      end

      def trial_days_left(now: Time.current)
        return unless subscription_trialing? && trial_ends_at

        [(trial_ends_at.to_date - now.to_date).to_i, 0].max
      end

      # Within Tiered.configuration.trial_warning of the trial's end.
      def trial_ending?(now: Time.current)
        subscription_trialing? && trial_ends_at.present? &&
          trial_ends_at - now <= Tiered.configuration.trial_warning
      end

      # Browse everything, change nothing. A trial past its end counts
      # already, before the expiry job runs.
      def read_only?(now: Time.current)
        tiered_assignment&.read_only?(now: now) || false
      end

      def writable?(now: Time.current)
        !read_only?(now: now)
      end

      def start_trial!(plan_key = nil, length: nil, now: Time.current)
        Services::Subscription.start_trial!(self, plan_key, length: length, now: now)
      end

      def expire_trial!(now: Time.current)
        result = tiered_assignment&.expire_trial(now: now) || false
        reset_tiered_cache
        result
      end

      def activate_plan!(plan_key, source: 'manual', now: Time.current)
        Services::Subscription.activate!(self, plan_key, source: source, now: now)
      end

      def suspend_plan!
        Services::Subscription.suspend!(self)
      end

      def change_trial_end!(ends_at, now: Time.current)
        Services::Subscription.change_trial_end!(self, ends_at, now: now)
      end

      def request_plan!(plan_key, now: Time.current)
        Services::Subscription.request_plan!(self, plan_key, now: now)
      end
    end
  end
end
