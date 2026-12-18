# frozen_string_literal: true

require 'test_helper'

module Tiered
  class PricingTest < Minitest::Test
    def define(&)
      Tiered.configuration.plan(:priced, &)
    end

    def test_prices_in_cents_read_back_as_money_in_the_configured_currency
      Tiered.configuration.currency = 'MXN'
      plan = define do |p|
        p.monthly_price 800_00
        p.annual_price 8_000_00
      end

      assert_equal Money.new(800_00, 'MXN'), plan.monthly_price
      assert_equal Money.new(8_000_00, 'MXN'), plan.annual_price
      assert_equal plan.annual_price, plan.price_for(:annual)
      assert_equal plan.monthly_price, plan.price_for('monthly')
      assert_raises(ArgumentError) { plan.price_for(:weekly) }
    end

    def test_a_plan_currency_wins_over_the_configuration
      Tiered.configuration.currency = 'MXN'
      plan = define do |p|
        p.currency 'USD'
        p.monthly_price 29_00
      end

      assert_equal 'USD', plan.monthly_price.currency.iso_code
    end

    def test_money_is_kept_as_given
      plan = define { |p| p.monthly_price Money.new(1_600_00, 'MXN') }

      assert_equal Money.new(1_600_00, 'MXN'), plan.monthly_price
    end

    def test_falls_back_to_money_default_currency
      previous = Money.default_currency
      Money.default_currency = 'MXN'
      plan = define { |p| p.monthly_price 100 }

      assert_equal 'MXN', plan.monthly_price.currency.iso_code
    ensure
      Money.default_currency = previous
    end

    def test_without_any_currency_reading_money_raises_but_free_still_works
      plan = define { |p| p.monthly_price 0 }

      assert_raises(ConfigurationError) { plan.monthly_price }
      assert_predicate plan, :free?
    end

    def test_annual_price_is_nil_unless_set
      Tiered.configuration.currency = 'MXN'

      assert_nil define { |p| p.monthly_price 100 }.annual_price
    end

    def test_free_and_paid_tiers_follow_the_prices
      user = create_user

      assert_predicate user, :free_tier?
      user.assign_plan!(:plus)

      assert_predicate user.reload, :paid_tier?
    end

    def test_an_annual_only_plan_is_not_free
      refute_predicate define { |p| p.annual_price 990_00 }, :free?
    end

    def test_price_still_sets_the_monthly_cents_with_a_deprecation
      plan = nil
      _, warnings = capture_deprecations { plan = define { |p| p.price 14_900 } }

      assert_equal 14_900, plan.price
      assert_equal 1, warnings.size
      Tiered.configuration.currency = 'MXN'

      assert_equal Money.new(14_900, 'MXN'), plan.monthly_price
    end

    private

    def capture_deprecations
      warnings = []
      behavior = Tiered.deprecator.behavior
      Tiered.deprecator.behavior = ->(message, *) { warnings << message }
      [yield, warnings]
    ensure
      Tiered.deprecator.behavior = behavior
    end
  end
end
