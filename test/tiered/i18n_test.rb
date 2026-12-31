# frozen_string_literal: true

require 'test_helper'
require 'yaml'

module Tiered
  class I18nTest < Minitest::Test
    LOCALES = File.expand_path('../../config/locales', __dir__)

    def setup
      super
      @user = create_user
      create_household(user: @user) # at the free plan's limit of 1
    end

    def keys(locale)
      flatten(YAML.load_file(File.join(LOCALES, "#{locale}.yml")).fetch(locale.to_s))
    end

    def flatten(hash, prefix = nil)
      hash.flat_map do |key, value|
        value.is_a?(Hash) ? flatten(value, [prefix, key].compact.join('.')) : [[prefix, key].compact.join('.')]
      end
    end

    def test_spanish_has_every_english_key
      assert_equal keys(:en).sort, keys(:'es-MX').sort
    end

    def test_quota_messages_follow_the_locale
      I18n.with_locale(:'es-MX') do
        assert_equal I18n.t('tiered.messages.quota_exceeded', current: 1, limit: 1),
                     @user.quota_check(:households).message
        assert_equal I18n.t('tiered.messages.quota_exceeded', current: 1, limit: 1),
                     Services::QuotaEnforcer.enforce(@user, :households).message
        refute_match(/Quota/, @user.quota_check(:households).message)
      end
    end

    def test_validation_error_follows_the_locale_and_names_the_quota
      I18n.backend.store_translations(:'es-MX', tiered: { quotas: { members: 'integrantes' } })
      account = Account.create!(name: 'Taller')
      Tiered.configure do |c|
        c.plan(:solo) do |p|
          p.quota :members, to: 1, type: :persistent, scope: lambda(&:members)
        end
      end
      account.assign_plan!(:solo)
      Member.create!(account: account, name: 'Owner')
      member = Member.new(account: account, name: 'Second')

      I18n.with_locale(:'es-MX') do
        refute_predicate member, :valid?
        expected = I18n.t('activerecord.errors.messages.quota_exceeded', quota: 'integrantes', current: 1, limit: 1)

        assert_equal [expected], member.errors.full_messages
      end
    end

    def test_custom_error_after_quota_still_wins
      household = Household.new(user: @user, name: 'Second')

      refute_predicate household, :valid?
      assert_equal ['Household limit exceeded'], household.errors.full_messages
    end

    def test_grace_message_counts_days
      @user.assign_plan!(:plus)
      3.times { |i| Household.new(user: @user, name: "Extra #{i}").save(validate: false) }

      I18n.with_locale(:'es-MX') do
        assert_equal I18n.t('tiered.messages.grace_started', count: 7),
                     Services::QuotaEnforcer.enforce(@user, :households).message
      end
    end

    def test_grace_end_date_needs_no_host_date_formats
      @user.assign_plan!(:plus)
      3.times { |i| Household.new(user: @user, name: "Extra #{i}").save(validate: false) }
      Services::QuotaEnforcer.enforce(@user, :households)
      grace_end = Models::QuotaState.last.exceeded_at + 7.days

      I18n.with_locale(:'es-MX') do
        assert_equal I18n.t('tiered.messages.grace_until', date: grace_end.strftime('%d/%m/%Y')),
                     Services::QuotaEnforcer.enforce(@user, :households).message
      end
      assert_equal "In grace period until #{grace_end.strftime('%B %-d, %Y')}",
                   Services::QuotaEnforcer.enforce(@user, :households).message
    end
  end
end
