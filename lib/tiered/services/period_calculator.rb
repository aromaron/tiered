# frozen_string_literal: true

module Tiered
  module Services
    class PeriodCalculator
      PERIOD_TYPES = {
        calendar_month: :calendar_month,
        calendar_week: :calendar_week,
        calendar_day: :calendar_day,
        billing_month: :billing_month,
        billing_year: :billing_year
      }.freeze

      # What a billing period becomes when the owner has no billing anchor yet.
      CALENDAR_FALLBACK = { billing_month: :calendar_month, billing_year: :calendar_year }.freeze

      class << self
        # Billing periods start on the anchor's date each month or year (an
        # anchor on the 31st starts on the 30th in a 30-day month). Without an
        # anchor they fall back to the calendar month or year.
        def calculate(period_type, reference_time = Time.current, anchor: nil)
          period_type = normalize_period_type(period_type)
          period_type = CALENDAR_FALLBACK[period_type] if CALENDAR_FALLBACK.key?(period_type) && anchor.nil?

          case period_type
          when :calendar_month
            calculate_calendar_month(reference_time)
          when :calendar_week
            calculate_calendar_week(reference_time)
          when :calendar_day
            calculate_calendar_day(reference_time)
          when :calendar_year
            { start: reference_time.beginning_of_year, end: reference_time.end_of_year }
          when :billing_month
            calculate_billing(reference_time, anchor, :months)
          when :billing_year
            calculate_billing(reference_time, anchor, :years)
          else
            raise ArgumentError, "Unknown period type: #{period_type}"
          end
        end

        # The period an owner's usage counts in, anchored to the owner's
        # billing date for billing periods. Checking and tracking both go
        # through here, so they key the same usage row.
        def for_owner(plan_owner, period_type, reference_time = Time.current)
          anchor = (plan_owner.billing_anchor_at if billing?(period_type) && plan_owner.respond_to?(:billing_anchor_at))
          calculate(period_type, reference_time, anchor: anchor)
        end

        def billing?(period_type)
          CALENDAR_FALLBACK.key?(normalize_period_type(period_type))
        end

        def normalize_period_type(period_type)
          case period_type
          when :month
            :calendar_month
          when :week
            :calendar_week
          when :day
            :calendar_day
          when :year
            :calendar_year
          else
            period_type
          end
        end

        def current_period(period_type = nil)
          period_type ||= Tiered.configuration.period_cycle
          calculate(period_type)
        end

        private

        def calculate_calendar_month(reference_time)
          start_time = reference_time.beginning_of_month
          end_time = reference_time.end_of_month
          { start: start_time, end: end_time }
        end

        def calculate_calendar_week(reference_time)
          start_time = reference_time.beginning_of_week
          end_time = reference_time.end_of_week
          { start: start_time, end: end_time }
        end

        def calculate_billing(reference_time, anchor, unit)
          anchor = anchor.in_time_zone.beginning_of_day
          reference_time = reference_time.in_time_zone
          steps = elapsed(anchor, reference_time, unit)
          steps -= 1 if anchor.advance(unit => steps) > reference_time
          next_start = anchor.advance(unit => steps + 1)
          { start: anchor.advance(unit => steps), end: next_start.yesterday.end_of_day }
        end

        def elapsed(anchor, reference_time, unit)
          years = reference_time.year - anchor.year
          unit == :years ? years : (years * 12) + reference_time.month - anchor.month
        end

        def calculate_calendar_day(reference_time)
          start_time = reference_time.beginning_of_day
          end_time = reference_time.end_of_day
          { start: start_time, end: end_time }
        end
      end
    end
  end
end
