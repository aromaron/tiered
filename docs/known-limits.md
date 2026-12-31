# Known limits

Each of these is a design limit, or needs a feature or a data migration.

- **Checking and tracking are separate steps.**
  - `guard_action` checks the quota and `ConsumptionTracker.track` records usage. Requests arriving together can each pass the check, so a per-period limit can be overrun by up to the number of concurrent requests.
  - Persistent quotas have the same gap between `count` and `INSERT`.
  - The counters themselves are exact: `used = used + n` is a single statement.
  - An atomic "consume if within the limit" is in the README's Later list.
- **`quota_limited_by` ignores `after_quota_policy`.**
  - The validation blocks at the limit even under `:grace_then_block` or `:just_warn`. Those policies only take effect through `guard_action` and `QuotaEnforcer`.
  - Applying them in a validation would write grace state on every `valid?` call.
- **At the limit counts as exceeded.** `within_quota?` is `current < limit`, meaning there is no room for one more. This is intended, and a grace period starts there.
- **The grace state clears only on an enforce call.** It clears when an enforce call sees the owner back within the quota. Severity is still correct in between, because it checks the quota first.
- **A second `quota_limited_by` on one model replaces the first.** The macro defines fixed method names (`check_quota_limit`, `plan_owner_for_quota`), so the second call's methods win.
- **Unknown plan keys fall back silently.**
  - A misspelled `default_plan` falls back to the first configured plan.
  - An assignment whose plan key is no longer configured resolves to the default plan.
- **`tiered_quota_states` has dead columns.**
  - `last_warning_threshold`, `last_warning_at` and `metadata` have been unused since 0.2.0 removed warning thresholds.
  - Dropping them needs a migration in every app that has the table.
- **Existing apps keep a nullable `used` column.** The `null: false` fix reaches new installs only. An app can add the constraint in its own migration.
- **Periods follow the app's time zone.** Period starts are computed from `Time.current`, so changing `config.time_zone` moves the boundary and splits that period's usage.
- **`price` is a bare integer with no currency.** A later version replaces it with Money.
- **The view helpers are now global.** With the engine fixed, `quota_remaining`, `quota_severity`, `quota_message` and `plan_allows?` are in every host view. An app helper with the same name may clash.
- **Only `en` and `es-MX` ship.** An app whose locale is plain `es` gets "Translation missing" for the gem's messages unless it falls back to `es-MX` or adds its own `es` keys.
- **Tested only on Ruby 4.0, Rails 8.1 and SQLite.**
