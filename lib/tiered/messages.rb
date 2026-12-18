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

    def quota_name(quota_key)
      I18n.t(quota_key, scope: 'tiered.quotas', default: quota_key.to_s.humanize(capitalize: false))
    end
  end
end
