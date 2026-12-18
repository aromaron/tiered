# frozen_string_literal: true

require 'test_helper'

module Tiered
  module Concerns
    # A plan owner can be an account with members, not only a user, and an
    # account with a single member works the same way (fleet rule HSE-4).
    class AccountOwnerTest < Minitest::Test
      def setup
        super
        Tiered.configure do |config|
          config.plan :team do |plan|
            plan.quota :members, to: 2, type: :persistent, scope: lambda(&:members)
            plan.quota :exports, to: 1, per: :month, type: :per_period
          end
        end
        @account = Account.create!(name: 'Taller')
        @account.assign_plan!(:team)
      end

      def test_account_with_one_member
        Member.create!(account: @account, name: 'Owner')

        assert_equal :team, @account.plan_key
        assert_equal 1, @account.quota_remaining(:members)
      end

      def test_member_limit_is_enforced_on_the_account
        Member.create!(account: @account, name: 'Owner')
        Member.create!(account: @account, name: 'Second')
        third = Member.new(account: @account, name: 'Third')

        refute_predicate third, :valid?
        refute @account.within_quota?(:members)
      end

      def test_usage_is_tracked_per_account
        Services::ConsumptionTracker.track(@account, :exports)

        refute @account.within_quota?(:exports)
        assert_equal 1, @account.tiered_usages.count
      end

      def test_sti_owner_rows_belong_to_its_associations
        organization = Organization.create!(name: 'Cooperativa')
        organization.assign_plan!(:team)
        Services::ConsumptionTracker.track(organization, :exports)

        assert_equal 1, organization.tiered_assignments.count
        assert_equal 1, organization.tiered_usages.count
        assert_equal :team, Account.find(organization.id).plan_key
      end

      def test_destroying_an_sti_owner_removes_its_rows
        organization = Organization.create!(name: 'Cooperativa')
        organization.assign_plan!(:team)
        organization.destroy!

        assert_equal 0, Tiered::Models::Assignment.where(plan_owner: organization).count
      end
    end
  end
end
