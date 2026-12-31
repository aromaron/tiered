# Later

Known follow-ups, not built yet. Remove an item when it ships.

## Subscriptions

- The payment gateway itself: payment records, a paid-through date and what happens when a renewal fails.
- Controller guards that refuse writes for a read-only owner. Apps check `read_only?` themselves for now.
- Removing the deprecated `plan.price` (0.5), and moving `price_string` to formatted Money or the app's locale files.

## Quotas

- An atomic "consume if within the limit" for per-period quotas, so concurrent requests can't overrun a limit.
- Applying `after_quota_policy` (grace, warn) to `quota_limited_by` validations, not only to controller guards.
- More than one `quota_limited_by` on the same model.
- Failing loudly at boot when `default_plan` names a plan that isn't configured.
- Dropping the unused `tiered_quota_states` warning columns, with a migration for existing apps.
