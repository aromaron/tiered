# frozen_string_literal: true

module Tiered
  module Rails
    module ViewHelpers
      def tiered_quota_alert(quota:, plan_owner:, **options)
        result = Services::QuotaChecker.check(plan_owner, quota)
        return '' if result.within_quota? || result.unlimited?

        css_class = options[:class] || 'tiered-quota-alert'
        severity = quota_severity(quota, plan_owner: plan_owner)
        message = quota_message(quota, plan_owner: plan_owner)

        render partial: 'tiered/quota_alert', locals: { css_class: css_class, severity: severity, message: message }
      end

      def tiered_quota_meter(quota:, plan_owner:, current: nil, max: nil, **options)
        result = Services::QuotaChecker.check(plan_owner, quota)
        current ||= result.current
        max ||= result.limit

        return '' if result.unlimited?

        percent = max.zero? ? 0 : (current.to_f / max * 100.0).round(2)
        percent = [percent, 100.0].min

        css_class = options[:class] || 'tiered-quota-meter'
        severity = quota_severity(quota, plan_owner: plan_owner)

        render partial: 'tiered/quota_meter',
               locals: { css_class: css_class, severity: severity, current: current, max: max,
                         percent: percent }
      end

      def quota_remaining(quota, plan_owner:)
        result = Services::QuotaChecker.check(plan_owner, quota)
        remaining = result.remaining
        remaining == Float::INFINITY ? '∞' : remaining
      end

      def quota_percent_used(quota, plan_owner:)
        result = Services::QuotaChecker.check(plan_owner, quota)
        result.percent_used
      end

      def quota_severity(quota, plan_owner:)
        Services::QuotaEnforcer.severity(plan_owner, quota)
      end

      def quota_message(quota, plan_owner:)
        result = Services::QuotaChecker.check(plan_owner, quota)
        return '' if result.within_quota? || result.unlimited?

        result.message || Messages.t(:quota_exceeded_for, quota: Messages.quota_name(quota))
      end

      def plan_allows?(feature_key, value, plan_owner:)
        plan = Services::PlanResolver.resolve(plan_owner)
        plan&.allows_feature?(feature_key, value) || false
      end
    end
  end
end
