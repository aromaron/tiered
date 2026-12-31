# frozen_string_literal: true

module Tiered
  # User-facing messages, looked up in the current locale under tiered.*.
  # Apps name their quotas under tiered.quotas.<quota_key>; without one, the
  # key itself is shown ("households").
  module Messages
    module_function

    def t(key, **)
      I18n.t(key, scope: 'tiered.messages', **)
    end

    # The gem's own format, so a message never depends on the host app's
    # date formats (an app without rails-i18n has none for es-MX).
    def date(time)
      I18n.l(time.to_date, format: t(:grace_until_date_format))
    end

    # trialing, active, read_only or suspended, as shown to users.
    def status_name(status)
      I18n.t(status, scope: 'tiered.statuses')
    end

    # Apps name their plans under tiered.plans.<plan_key>; without one, the
    # plan's configured name is shown.
    def plan_name(plan)
      I18n.t(plan.key, scope: 'tiered.plans', default: plan.name || plan.key.to_s.humanize)
    end

    def quota_name(quota_key)
      I18n.t(quota_key, scope: 'tiered.quotas', default: quota_key.to_s.humanize(capitalize: false))
    end
  end
end
