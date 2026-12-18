# frozen_string_literal: true

module Tiered
  # Plan prices as Money (fleet decision D2): stored as given, in cents or as
  # Money, and turned into Money only when read, so an app that never reads
  # them needs no currency.
  module PlanPricing
    # Monthly and annual prices, given in the currency's minor unit (cents)
    # or as Money, and read back as Money. The annual price is nil when the
    # plan has none.
    def monthly_price(value = nil)
      return to_money(@monthly_price) if value.nil?

      @monthly_price = value
    end

    def annual_price(value = nil)
      return to_money(@annual_price) if value.nil?

      @annual_price = value
    end

    # :monthly or :annual, for a gateway charging an interval.
    def price_for(interval)
      case interval.to_sym
      when :monthly then monthly_price
      when :annual then annual_price
      else raise ArgumentError, "Unknown billing interval: #{interval}"
      end
    end

    # The plan's currency, else config.currency, else Money.default_currency.
    def currency(value = nil)
      return @currency || Tiered.configuration.currency || Money.default_currency if value.nil?

      @currency = value
    end

    # Free: no monthly price, and no annual one either.
    def free?
      [@monthly_price, @annual_price].compact.all? { |price| cents(price).zero? }
    end

    # Deprecated: the monthly price in cents. Use monthly_price.
    def price(value = nil)
      return cents(@monthly_price) if value.nil?

      Tiered.deprecator.warn('plan.price is deprecated; use plan.monthly_price (cents or Money)')
      @monthly_price = value
    end

    private

    def to_money(price)
      return if price.nil?
      return price if price.is_a?(Money)

      currency = self.currency
      unless currency
        raise ConfigurationError, "No currency for plan #{key}. Set config.currency or Money.default_currency."
      end

      Money.new(price, currency)
    end

    def cents(price)
      price.is_a?(Money) ? price.cents : price.to_i
    end
  end
end
