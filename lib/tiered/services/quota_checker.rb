# frozen_string_literal: true

module Tiered
  module Services
    class QuotaChecker
      class Result
        attr_reader :within_quota, :current, :limit, :quota_key, :quota_type, :message

        def initialize(within_quota:, current:, limit:, quota_key:, quota_type:, message: nil)
          @within_quota = within_quota
          @current = current
          @limit = limit
          @quota_key = quota_key
          @quota_type = quota_type
          @message = message
        end

        def within_quota?
          @within_quota
        end

        def exceeded?
          !@within_quota
        end

        def unlimited?
          @limit == Float::INFINITY
        end

        def remaining
          return Float::INFINITY if unlimited?
          return 0 if exceeded?

          @limit - @current
        end

        def percent_used
          return 0.0 if unlimited?
          return 100.0 if @limit.zero?

          (@current.to_f / @limit * 100.0).round(2)
        end
      end

      class << self
        def check(plan_owner, quota_key, plan: nil)
          plan ||= PlanResolver.resolve(plan_owner)
          quota_def = plan.quota_for(quota_key)

          unless quota_def
            return Result.new(
              within_quota: true,
              current: 0,
              limit: Float::INFINITY,
              quota_key: quota_key,
              quota_type: :none,
              message: Messages.t(:no_quota, quota: Messages.quota_name(quota_key))
            )
          end

          if quota_def[:type] == :persistent
            check_persistent_quota(plan_owner, quota_key, quota_def, plan)
          elsif quota_def[:type] == :per_period
            check_period_quota(plan_owner, quota_key, quota_def, plan)
          else
            raise Error, "Unknown quota type: #{quota_def[:type]}"
          end
        end

        # A quota scope returns a relation to count, or the count itself.
        def count(relation)
          case relation
          when Integer then relation
          else relation.respond_to?(:count) ? relation.count : 0
          end
        end

        private

        def unlimited_result(quota_key)
          Result.new(within_quota: true, current: 0, limit: Float::INFINITY, quota_key: quota_key,
                     quota_type: :persistent)
        end

        def check_persistent_quota(plan_owner, quota_key, quota_def, _plan)
          limit = quota_def[:to]

          scope = quota_def[:scope]
          return unlimited_result(quota_key) if limit == Float::INFINITY && scope.nil?

          unless scope
            raise Error, "Scope required for persistent quota #{quota_key}. Provide a scope in plan definition."
          end

          current = count(scope.call(plan_owner))
          within_quota = current < limit

          Result.new(
            within_quota: within_quota,
            current: current,
            limit: limit,
            quota_key: quota_key,
            quota_type: :persistent,
            message: within_quota ? nil : Messages.t(:quota_exceeded, current: current, limit: limit)
          )
        end

        def check_period_quota(plan_owner, quota_key, quota_def, _plan)
          limit = quota_def[:to]
          period_type = quota_def[:per] || Tiered.configuration.period_cycle
          period = PeriodCalculator.for_owner(plan_owner, period_type)

          usage = Models::Usage.find_by(plan_owner: plan_owner, quota_key: quota_key, period_start: period[:start])

          current = usage&.used || 0
          within_quota = current < limit

          Result.new(
            within_quota: within_quota,
            current: current,
            limit: limit,
            quota_key: quota_key,
            quota_type: :per_period,
            message: within_quota ? nil : Messages.t(:period_quota_exceeded, current: current, limit: limit)
          )
        end
      end
    end
  end
end
