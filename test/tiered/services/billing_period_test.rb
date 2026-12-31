# frozen_string_literal: true

require 'test_helper'

module Tiered
  module Services
    class BillingPeriodTest < Minitest::Test
      def period(type, at, anchor)
        PeriodCalculator.calculate(type, at, anchor: anchor)
      end

      def test_billing_month_starts_on_the_anchor_day
        result = period(:billing_month, Time.utc(2026, 3, 20, 9), Time.utc(2026, 1, 15, 14, 30))

        assert_equal Time.utc(2026, 3, 15), result[:start]
        assert_equal Time.utc(2026, 4, 14).end_of_day, result[:end]
      end

      def test_before_the_anchor_day_the_period_started_last_month
        result = period(:billing_month, Time.utc(2026, 3, 10), Time.utc(2026, 1, 15))

        assert_equal Time.utc(2026, 2, 15), result[:start]
        assert_equal Time.utc(2026, 3, 14).end_of_day, result[:end]
      end

      def test_an_anchor_on_the_31st_starts_on_the_last_day_of_shorter_months
        anchor = Time.utc(2026, 1, 31)

        february = period(:billing_month, Time.utc(2026, 3, 1), anchor)

        assert_equal Time.utc(2026, 2, 28), february[:start]
        assert_equal Time.utc(2026, 3, 30).end_of_day, february[:end]

        march = period(:billing_month, Time.utc(2026, 3, 31), anchor)

        assert_equal Time.utc(2026, 3, 31), march[:start]
        assert_equal Time.utc(2026, 4, 29).end_of_day, march[:end]
      end

      def test_billing_year_starts_on_the_anniversary
        result = period(:billing_year, Time.utc(2027, 5, 1), Time.utc(2026, 6, 10))

        assert_equal Time.utc(2026, 6, 10), result[:start]
        assert_equal Time.utc(2027, 6, 9).end_of_day, result[:end]
      end

      def test_periods_start_at_midnight_in_the_app_time_zone
        Time.use_zone('America/Mexico_City') do
          anchor = Time.zone.local(2026, 1, 15, 23, 30)
          result = period(:billing_month, Time.zone.local(2026, 3, 15, 0, 10), anchor)

          assert_equal Time.zone.local(2026, 3, 15), result[:start]
        end
      end

      def test_without_an_anchor_billing_periods_fall_back_to_the_calendar
        at = Time.utc(2026, 3, 20)

        assert_equal Time.utc(2026, 3, 1), period(:billing_month, at, nil)[:start]
        assert_equal Time.utc(2026, 1, 1), period(:billing_year, at, nil)[:start]
      end

      def test_checking_and_tracking_use_the_owners_anchor
        user = create_user
        Tiered.configuration.find_plan(:free).quota :exports, to: 2, per: :billing_month, type: :per_period
        user.activate_plan!(:free, now: Time.utc(2026, 1, 15))

        travel_to_time(Time.utc(2026, 3, 14, 12)) do
          2.times { ConsumptionTracker.track(user, :exports) }

          refute user.within_quota?(:exports)
        end

        travel_to_time(Time.utc(2026, 3, 15, 0, 1)) do
          assert user.within_quota?(:exports)
          assert_equal Time.utc(2026, 3, 15), ConsumptionTracker.track(user, :exports).period_start
        end
      end

      def test_billing_month_as_the_default_cycle
        Tiered.configuration.period_cycle = :billing_month
        Tiered.configuration.find_plan(:free).quota :exports, to: 5, type: :per_period
        user = create_user
        user.activate_plan!(:free, now: Time.utc(2026, 1, 20))

        travel_to_time(Time.utc(2026, 2, 3)) do
          assert_equal Time.utc(2026, 1, 20), ConsumptionTracker.track(user, :exports).period_start
        end
      end
    end
  end
end
