# frozen_string_literal: true

require 'active_support/core_ext/integer/time'

module Tiered
  class Configuration
    attr_accessor :default_plan, :period_cycle, :plan_owner_resolver, :redirect_on_blocked_limit, :grace_period_days,
                  :trial_plan, :trial_length, :trial_warning, :currency

    def initialize
      @default_plan = :free
      @period_cycle = :calendar_month
      @plan_owner_resolver = nil
      @redirect_on_blocked_limit = nil
      @grace_period_days = 7
      # The plan a trial runs on (nil: the default plan), how long it lasts,
      # and how close to its end trial_ending? turns true.
      @trial_plan = nil
      @trial_length = 30.days
      @trial_warning = 7.days
      # Plan prices' currency; nil uses Money.default_currency (set by
      # money-rails' initializer).
      @currency = nil
      @plans = {}
    end

    def plan(key)
      plan_def = PlanDefinition.new(key)
      yield(plan_def) if block_given?
      @plans[key.to_sym] = plan_def
    end

    attr_reader :plans

    def find_plan(key)
      @plans[key.to_sym]
    end
  end
end
