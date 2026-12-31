# frozen_string_literal: true

module Tiered
  module Services
    class QuotaEnforcer
      class Result
        attr_reader :allowed, :message, :policy, :quota_key

        def initialize(allowed:, policy:, quota_key:, message: nil)
          @allowed = allowed
          @message = message
          @policy = policy
          @quota_key = quota_key
        end

        def allowed?
          @allowed
        end

        def blocked?
          !@allowed
        end
      end

      class << self
        def enforce(plan_owner, quota_key, plan: nil)
          plan ||= PlanResolver.resolve(plan_owner)
          quota_def = plan.quota_for(quota_key)

          unless quota_def
            return Result.new(allowed: true, policy: :none, quota_key: quota_key,
                              message: Messages.t(:no_quota, quota: Messages.quota_name(quota_key)))
          end

          check_result = QuotaChecker.check(plan_owner, quota_key, plan: plan)

          if check_result.within_quota? || check_result.unlimited?
            clear_grace_period(plan_owner, quota_key)
            return Result.new(allowed: true, policy: plan.after_quota_policy, quota_key: quota_key)
          end

          # Quota exceeded - apply policy
          policy = plan.after_quota_policy || :block_usage

          case policy
          when :block_usage
            Result.new(
              allowed: false,
              message: check_result.message || Messages.t(:quota_exceeded_for, quota: Messages.quota_name(quota_key)),
              policy: policy,
              quota_key: quota_key
            )
          when :grace_then_block
            enforce_grace_period(plan_owner, quota_key, plan)
          when :just_warn
            Result.new(
              allowed: true,
              message: check_result.message || Messages.t(:quota_warning, quota: Messages.quota_name(quota_key)),
              policy: policy,
              quota_key: quota_key
            )
          else
            raise Error, "Unknown policy: #{policy}"
          end
        end

        # :ok, :warning, :grace or :blocked. Read-only: a grace period that has
        # ended counts as blocked even before the next enforce call records it.
        def severity(plan_owner, quota_key, plan: nil)
          plan ||= PlanResolver.resolve(plan_owner)
          result = QuotaChecker.check(plan_owner, quota_key, plan: plan)
          return :ok if result.within_quota? || result.unlimited?

          case plan.after_quota_policy || :block_usage
          when :block_usage then :blocked
          when :grace_then_block then grace_ended?(plan_owner, quota_key, plan) ? :blocked : :grace
          else :warning
          end
        end

        private

        def grace_days(plan)
          plan.grace_period_days || Tiered.configuration.grace_period_days || 7
        end

        def grace_ended?(plan_owner, quota_key, plan)
          state = Models::QuotaState.find_by(plan_owner: plan_owner, quota_key: quota_key)
          return false unless state&.exceeded_at

          state.blocked? || Time.current >= state.exceeded_at + grace_days(plan).days
        end

        # Back within the quota: the next overage starts a fresh grace period.
        def clear_grace_period(plan_owner, quota_key)
          states = Models::QuotaState.where(plan_owner: plan_owner, quota_key: quota_key)
          states.delete_all if states.exists?
        end

        def enforce_grace_period(plan_owner, quota_key, plan)
          quota_state = find_or_start_grace_period(plan_owner, quota_key)
          grace_end = quota_state.exceeded_at + grace_days(plan).days

          if quota_state.previously_new_record?
            Result.new(
              allowed: true,
              message: Messages.t(:grace_started, count: grace_days(plan)),
              policy: :grace_then_block,
              quota_key: quota_key
            )
          elsif Time.current < grace_end
            Result.new(
              allowed: true,
              message: Messages.t(:grace_until, date: Messages.date(grace_end)),
              policy: :grace_then_block,
              quota_key: quota_key
            )
          else
            quota_state.update!(blocked_at: Time.current) unless quota_state.blocked?
            Result.new(
              allowed: false,
              message: Messages.t(:grace_expired, quota: Messages.quota_name(quota_key)),
              policy: :grace_then_block,
              quota_key: quota_key
            )
          end
        end

        # Same race as the first usage row: the loser reads the winner's row.
        def find_or_start_grace_period(plan_owner, quota_key)
          Models::QuotaState.find_or_create_by!(plan_owner: plan_owner, quota_key: quota_key) do |state|
            state.exceeded_at = Time.current
          end
        rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
          Models::QuotaState.find_by!(plan_owner: plan_owner, quota_key: quota_key)
        end
      end
    end
  end
end
