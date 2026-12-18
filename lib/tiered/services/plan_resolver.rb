# frozen_string_literal: true

module Tiered
  module Services
    class PlanResolver
      class << self
        def resolve(plan_owner)
          # An assigned plan wins; a missing or unknown one falls back to the default.
          assignment = Models::Assignment.find_by(plan_owner: plan_owner)

          if assignment
            plan = PlanRegistry.find(assignment.plan_key)
            return plan if plan
          end

          default_plan = PlanRegistry.default
          unless default_plan
            raise ConfigurationError,
                  'No default plan configured. Set Tiered.configuration.default_plan'
          end

          default_plan
        end

        def assign_plan!(plan_owner, plan_key, source: 'manual')
          plan = PlanRegistry.find(plan_key)
          raise PlanNotFoundError, plan_key unless plan

          assignment = Models::Assignment.find_or_initialize_by(plan_owner: plan_owner)

          assignment.plan_key = plan_key
          assignment.source = source
          assignment.save!
          assignment
        end

        def remove_plan!(plan_owner)
          Models::Assignment.find_by(plan_owner: plan_owner)&.destroy!
        end
      end
    end
  end
end
