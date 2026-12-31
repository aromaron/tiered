# frozen_string_literal: true

require 'test_helper'

module Tiered
  module Services
    class SubscriptionTest < Minitest::Test
      NOW = Time.utc(2026, 12, 18, 12)

      def setup
        super
        @user = create_user
      end

      def test_payment_confirmed_activates_the_plan_and_publishes_an_event
        @user.start_trial!(:plus, length: 1.day, now: NOW)
        events = []
        callback = ->(*, payload) { events << payload }

        assignment = ActiveSupport::Notifications.subscribed(callback, 'payment_confirmed.tiered') do
          Tiered.payment_confirmed(@user, plan_key: :plus, source: 'gateway', now: NOW + 2.days, reference: 'pay_1')
        end

        assert_predicate assignment, :status_active?
        assert_equal 'gateway', assignment.source
        assert_equal NOW + 2.days, assignment.billing_anchor_at
        assert_equal 1, events.size
        assert_equal @user, events.first[:plan_owner]
        assert_equal :plus, events.first[:plan_key]
        assert_equal 'pay_1', events.first[:reference]
        assert_equal assignment, events.first[:assignment]
      end

      def test_a_renewal_keeps_the_billing_anchor
        Tiered.payment_confirmed(@user, plan_key: :plus, source: 'gateway', now: NOW)
        Tiered.payment_confirmed(@user, plan_key: :plus, source: 'gateway', now: NOW + 1.month)

        assert_equal NOW, @user.reload.billing_anchor_at
        assert_equal 1, Models::Assignment.where(plan_owner: @user).count
      end

      def test_payment_for_an_unknown_plan_raises_and_changes_nothing
        assert_raises(PlanNotFoundError) do
          Tiered.payment_confirmed(@user, plan_key: :missing, source: 'gateway')
        end
        assert_nil @user.tiered_assignment
      end

      def test_a_row_created_by_another_process_is_written_to
        other = Models::Assignment.create!(plan_owner: @user, plan_key: 'free', source: 'manual')
        stale = Models::Assignment.new(plan_owner: @user)
        calls = 0
        builder = lambda do |*|
          calls += 1
          calls == 1 ? stale : Models::Assignment.find(other.id)
        end

        Models::Assignment.stub(:find_or_initialize_by, builder) { @user.suspend_plan! }

        assert_equal 2, calls
        assert_predicate other.reload, :status_suspended?
        assert_equal 1, Models::Assignment.where(plan_owner: @user).count
      end

      def test_status_is_validated
        assignment = Models::Assignment.new(plan_owner: @user, plan_key: 'free', source: 'manual', status: 'paused')

        refute_predicate assignment, :valid?
        assert assignment.errors.of_kind?(:status, :inclusion)
      end
    end
  end
end
