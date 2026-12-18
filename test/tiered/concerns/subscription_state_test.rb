# frozen_string_literal: true

require 'test_helper'

module Tiered
  module Concerns
    class SubscriptionStateTest < Minitest::Test
      NOW = Time.utc(2026, 12, 18, 12)

      def setup
        super
        Tiered.configuration.trial_plan = :plus
        @user = create_user
      end

      def test_an_owner_without_an_assignment_is_active_and_writable
        assert_equal :active, @user.subscription_status
        assert_predicate @user, :subscription_active?
        assert_predicate @user, :writable?
        refute_predicate @user, :read_only?
        refute_predicate @user, :on_trial?
        refute_predicate @user, :trial_over?
        refute_predicate @user, :trial_ending?
        assert_nil @user.trial_days_left
        assert_nil @user.trial_ends_at
      end

      def test_start_trial_uses_the_configured_plan_and_length
        Tiered.configuration.trial_length = 14.days
        @user.start_trial!(now: NOW)

        assert_equal :plus, @user.plan_key
        assert_predicate @user, :subscription_trialing?
        assert_equal NOW + 14.days, @user.trial_ends_at
        assert @user.on_trial?(now: NOW)
        assert_equal 14, @user.trial_days_left(now: NOW)
        assert_equal 'trial', @user.tiered_assignment.source
      end

      def test_start_trial_falls_back_to_the_current_plan
        Tiered.configuration.trial_plan = nil
        @user.start_trial!(now: NOW)

        assert_equal :free, @user.plan_key
      end

      def test_trial_ending_follows_the_configured_warning
        Tiered.configuration.trial_warning = 3.days
        @user.start_trial!(length: 10.days, now: NOW)

        refute @user.trial_ending?(now: NOW + 6.days)
        assert @user.trial_ending?(now: NOW + 7.days)
      end

      def test_a_trial_past_its_end_is_read_only_before_any_job
        @user.start_trial!(length: 30.days, now: NOW)
        later = NOW + 30.days

        assert @user.trial_over?(now: later)
        assert @user.read_only?(now: later)
        refute @user.writable?(now: later)
        refute @user.on_trial?(now: later)
        assert_equal 0, @user.trial_days_left(now: later + 2.days)
        assert_predicate @user, :subscription_trialing?
      end

      def test_expire_trial_marks_a_finished_trial_read_only
        @user.start_trial!(length: 1.day, now: NOW)

        refute @user.expire_trial!(now: NOW)
        assert @user.expire_trial!(now: NOW + 1.day)
        assert_predicate @user, :subscription_read_only?
        assert_predicate @user, :read_only?
      end

      def test_expire_trials_on_the_owner_class_expires_only_finished_trials_of_that_type
        finished = create_user(name: 'Finished')
        running = create_user(name: 'Running')
        account = Account.create!(name: 'Other type')
        finished.start_trial!(length: 1.day, now: NOW)
        running.start_trial!(length: 30.days, now: NOW)
        account.start_trial!(length: 1.day, now: NOW)

        assert_equal 1, User.expire_trials(now: NOW + 2.days)
        assert_predicate finished.reload, :subscription_read_only?
        assert_predicate running.reload, :subscription_trialing?
        assert_predicate account.reload, :subscription_trialing?
      end

      def test_tiered_expire_trials_covers_every_owner_type
        account = Account.create!(name: 'Account')
        account.start_trial!(length: 1.day, now: NOW)
        @user.start_trial!(length: 1.day, now: NOW)

        assert_equal 2, Tiered.expire_trials(now: NOW + 1.day)
        assert_predicate account.reload, :subscription_read_only?
      end

      def test_activate_plan_makes_the_owner_active_and_clears_the_request
        @user.start_trial!(length: 1.day, now: NOW)
        @user.request_plan!(:plus, now: NOW)
        @user.activate_plan!(:plus, now: NOW + 2.days)

        assert_predicate @user, :subscription_active?
        assert @user.writable?(now: NOW + 2.days)
        assert_nil @user.requested_plan
        assert_nil @user.plan_requested_at
        assert_equal NOW + 2.days, @user.billing_anchor_at
      end

      def test_activation_keeps_the_first_billing_anchor
        @user.activate_plan!(:plus, now: NOW)
        @user.activate_plan!(:free, now: NOW + 40.days)

        assert_equal NOW, @user.billing_anchor_at
        assert_equal :free, @user.plan_key
      end

      def test_suspend_plan_makes_any_owner_read_only
        @user.suspend_plan!

        assert_predicate @user, :subscription_suspended?
        assert_predicate @user, :read_only?
        assert_equal :free, @user.plan_key
      end

      def test_change_trial_end_to_the_past_makes_it_read_only_and_a_later_one_reopens_it
        @user.start_trial!(length: 30.days, now: NOW)

        assert @user.change_trial_end!(NOW - 1.day, now: NOW)
        assert_predicate @user, :subscription_read_only?

        assert @user.change_trial_end!(NOW + 5.days, now: NOW)
        assert_predicate @user, :subscription_trialing?
        assert_equal NOW + 5.days, @user.trial_ends_at
      end

      def test_change_trial_end_refuses_without_a_trial_or_without_a_change
        refute @user.change_trial_end!(NOW + 5.days, now: NOW)

        @user.start_trial!(length: 5.days, now: NOW)

        refute @user.change_trial_end!(NOW + 5.days, now: NOW)

        @user.activate_plan!(:plus, now: NOW)

        refute @user.change_trial_end!(NOW + 9.days, now: NOW)
      end

      def test_request_plan_records_the_request
        @user.request_plan!(:plus, now: NOW)

        assert_equal :plus, @user.requested_plan.key
        assert_equal NOW, @user.plan_requested_at
        assert_equal :free, @user.plan_key
        assert_raises(PlanNotFoundError) { @user.request_plan!(:missing) }
      end

      def test_assign_plan_keeps_the_status
        @user.suspend_plan!
        @user.assign_plan!(:plus)

        assert_equal :plus, @user.plan_key
        assert_predicate @user, :subscription_suspended?
      end

      def test_remove_plan_keeps_a_suspended_owner_suspended
        @user.activate_plan!(:plus)
        @user.suspend_plan!
        @user.remove_plan!

        assert_equal :free, @user.plan_key
        assert_predicate @user, :subscription_suspended?
      end

      def test_remove_plan_keeps_a_finished_trial_read_only_before_the_job
        @user.start_trial!(length: 1.day, now: NOW)

        travel_to_time(NOW + 2.days) { @user.remove_plan! }

        assert_equal :free, @user.plan_key
        assert_predicate @user, :subscription_read_only?
        assert_predicate @user, :read_only?
      end

      def test_remove_plan_drops_a_running_trial
        @user.start_trial!(length: 30.days, now: NOW)
        travel_to_time(NOW + 1.day) { @user.remove_plan! }

        assert_nil @user.tiered_assignment
      end

      def test_remove_plan_drops_an_active_assignment
        @user.activate_plan!(:plus)
        @user.remove_plan!

        assert_nil @user.tiered_assignment
        assert_equal :free, @user.plan_key
      end

      def test_status_and_plan_names_follow_the_locale
        @user.start_trial!(now: NOW)

        assert_equal 'Trial', @user.human_subscription_status
        I18n.with_locale(:'es-MX') do
          assert_equal 'En prueba', @user.human_subscription_status
          assert_equal 'Plus', PlanRegistry.find(:plus).human_name
        end
      end

      def test_quota_overages_for_lists_persistent_quotas_over_the_target_plan
        @user.assign_plan!(:plus)
        3.times { |i| create_household(user: @user, name: "Household #{i}") }

        assert_equal({ households: 3 }, @user.quota_overages_for(:free))
        assert_empty @user.quota_overages_for(:plus)
      end

      def test_a_quota_scope_may_return_a_count
        Tiered.configuration.find_plan(:free).quota :seats, to: 2, scope: ->(_owner) { 3 }

        refute @user.within_quota?(:seats)
        assert_equal({ seats: 3 }, @user.quota_overages_for(:free).slice(:seats))
      end
    end
  end
end
