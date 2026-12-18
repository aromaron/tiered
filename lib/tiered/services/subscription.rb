# frozen_string_literal: true

module Tiered
  module Services
    # Changes to an owner's subscription state. Every change writes the
    # owner's one assignment row, creating it on the current plan if needed.
    class Subscription
      class << self
        def start_trial!(plan_owner, plan_key = nil, length: nil, now: Time.current, source: 'trial')
          plan_key ||= Tiered.configuration.trial_plan || PlanResolver.resolve(plan_owner).key
          length ||= Tiered.configuration.trial_length
          write!(plan_owner, plan_key: plan_key, source: source, status: :trialing, trial_ends_at: now + length)
        end

        # Puts the owner on a paid plan: active, with no pending request. The
        # first activation anchors the billing periods.
        def activate!(plan_owner, plan_key, source: 'manual', now: Time.current)
          assignment = find_or_build(plan_owner)
          write!(plan_owner, plan_key: plan_key, source: source, status: :active,
                             requested_plan_key: nil, plan_requested_at: nil,
                             billing_anchor_at: assignment.billing_anchor_at || now)
        end

        def suspend!(plan_owner)
          write!(plan_owner, status: :suspended)
        end

        # Moves a running or expired trial's end. An end already past makes
        # it read-only at once; a later one reopens an expired trial. Returns
        # false when the owner has no trial or nothing changes, like save.
        def change_trial_end!(plan_owner, ends_at, now: Time.current) # rubocop:disable Naming/PredicateMethod
          assignment = find_or_build(plan_owner)
          return false unless assignment.persisted? && (assignment.status_trialing? || assignment.status_read_only?)

          status = ends_at <= now ? 'read_only' : 'trialing'
          return false if assignment.trial_ends_at == ends_at && assignment.status == status

          write!(plan_owner, status: status, trial_ends_at: ends_at)
          true
        end

        # Records that the owner asked for a plan, for someone (or a gateway)
        # to activate it.
        def request_plan!(plan_owner, plan_key, now: Time.current)
          PlanRegistry.find(plan_key) || raise(PlanNotFoundError, plan_key)
          write!(plan_owner, requested_plan_key: plan_key.to_s, plan_requested_at: now)
        end

        # The hook a payment gateway calls once a payment is confirmed: it
        # activates (or renews) the plan and publishes
        # payment_confirmed.tiered for the app to react to.
        def payment_confirmed!(plan_owner, plan_key:, source:, now: Time.current, **details)
          ActiveSupport::Notifications.instrument(
            'payment_confirmed.tiered', plan_owner: plan_owner, plan_key: plan_key.to_sym, source: source, **details
          ) do |payload|
            payload[:assignment] = activate!(plan_owner, plan_key, source: source, now: now)
          end
        end

        private

        def find_or_build(plan_owner)
          Models::Assignment.find_or_initialize_by(plan_owner: plan_owner)
        end

        def write!(plan_owner, plan_key: nil, source: nil, **attributes)
          raise PlanNotFoundError, plan_key if plan_key && !PlanRegistry.find(plan_key)

          attempts = 0
          begin
            assignment = assign(find_or_build(plan_owner), plan_owner, plan_key, source, attributes)
          rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid => e
            # Another process created the row first (caught by the unique
            # index, or by the validation once it committed); write to theirs.
            raise unless (attempts += 1) == 1 && row_taken?(e)

            retry
          end
          plan_owner.reset_tiered_cache if plan_owner.respond_to?(:reset_tiered_cache)
          assignment
        end

        def row_taken?(error)
          !error.is_a?(ActiveRecord::RecordInvalid) || error.record.errors.of_kind?(:plan_owner_id, :taken)
        end

        def assign(assignment, plan_owner, plan_key, source, attributes)
          assignment.plan_key = plan_key.to_s if plan_key
          assignment.plan_key ||= PlanResolver.resolve(plan_owner).key.to_s
          assignment.source = source if source
          assignment.source ||= 'manual'
          assignment.update!(attributes)
          assignment
        end
      end
    end
  end
end
