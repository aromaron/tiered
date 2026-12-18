# frozen_string_literal: true

module Tiered
  module Concerns
    module HasPlan
      extend ActiveSupport::Concern
      include SubscriptionState

      included do
        has_many :tiered_assignments,
                 class_name: 'Tiered::Models::Assignment',
                 as: :plan_owner,
                 dependent: :destroy

        has_many :tiered_quota_states,
                 class_name: 'Tiered::Models::QuotaState',
                 as: :plan_owner,
                 dependent: :destroy

        has_many :tiered_usages,
                 class_name: 'Tiered::Models::Usage',
                 as: :plan_owner,
                 dependent: :destroy
      end

      class_methods do
        # Expires this owner type's finished trials, for a recurring job.
        def expire_trials(now: Time.current)
          Models::Assignment.where(plan_owner_type: polymorphic_name).then do |assignments|
            assignments.trials_over(now).find_each.count { |assignment| assignment.expire_trial(now: now) }
          end
        end
      end

      def current_plan
        @current_plan ||= Services::PlanResolver.resolve(self)
      end

      def reload(*)
        reset_tiered_cache
        super
      end

      def reset_tiered_cache
        @current_plan = nil
        @tiered_assignment = nil
      end

      # The owner's one assignment row, or nil on the default plan.
      def tiered_assignment
        return @tiered_assignment if defined?(@tiered_assignment) && @tiered_assignment

        @tiered_assignment = Models::Assignment.find_by(plan_owner: self)
      end

      def plan_key
        current_plan&.key
      end

      def plan_allows?(feature_key, value)
        current_plan&.allows_feature?(feature_key, value) || false
      end

      def within_quota?(quota_key)
        result = Services::QuotaChecker.check(self, quota_key)
        result.within_quota?
      end

      def quota_check(quota_key)
        Services::QuotaChecker.check(self, quota_key)
      end

      def plan_quota_for(quota_key)
        quota_def = current_plan&.quota_for(quota_key)
        quota_def&.dig(:to) || 0
      end

      def quota_remaining(quota_key)
        result = Services::QuotaChecker.check(self, quota_key)
        result.remaining
      end

      def quota_percent_used(quota_key)
        result = Services::QuotaChecker.check(self, quota_key)
        result.percent_used
      end

      # Changes the plan only; the subscription status stays as it is.
      def assign_plan!(plan_key, source: 'manual')
        reset_tiered_cache
        Services::PlanResolver.assign_plan!(self, plan_key, source: source)
      end

      def remove_plan!
        reset_tiered_cache
        Services::PlanResolver.remove_plan!(self)
      end

      # What would have to change before moving to that plan: each persistent
      # quota whose current count is over the plan's limit, with the count.
      def quota_overages_for(plan_key)
        plan = PlanRegistry.find(plan_key) || raise(PlanNotFoundError, plan_key)
        plan.quotas.each_with_object({}) do |(quota_key, quota_def), overages|
          next unless quota_def[:type] == :persistent && quota_def[:scope]

          result = Services::QuotaChecker.check(self, quota_key, plan: plan)
          overages[quota_key] = result.current if result.current > result.limit
        end
      end

      def free_tier?
        plan = current_plan
        return false unless plan

        plan.price.zero?
      end

      def paid_tier?
        !free_tier?
      end

      def quota_severity(quota_key)
        Services::QuotaEnforcer.severity(self, quota_key)
      end

      def quota_message(quota_key)
        result = Services::QuotaChecker.check(self, quota_key)
        return '' if result.within_quota? || result.unlimited?

        result.message || Messages.t(:quota_exceeded_for, quota: Messages.quota_name(quota_key))
      end
    end
  end
end
