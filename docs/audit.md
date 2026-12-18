# Audit of tiered 0.3

Fleet roadmap task T12, December 2026. Every service, concern, model, view helper, the generator and the tests were read. The tests ran on Ruby 4.0 with Rails 8.1 and SQLite. New features are left to T13 and listed under "Later" in the README.

## Fixed

| Finding | Fixed in |
| --- | --- |
| `Tiered::Engine` was never defined. Inside `module Tiered`, `Rails::Engine` resolved to `Tiered::Rails`, so host apps got no view helpers, partials or engine initializers. No test booted an app, so nothing caught it. | [#9](https://github.com/aromaron/tiered/pull/9) |
| Rows were keyed by `class.name`, while the associations use the base class. STI owners lost their rows from `has_many` and `dependent: :destroy`. | [#10](https://github.com/aromaron/tiered/pull/10) |
| `to: :unlimited` on a persistent quota without `scope:` raised, as in the README's own example. | [#10](https://github.com/aromaron/tiered/pull/10) |
| The grace period never reset. A later overage was judged against the first `exceeded_at` and blocked at once. | [#10](https://github.com/aromaron/tiered/pull/10) |
| `quota_severity` reported `:grace` after the grace period ended, until the next `enforce` call set `blocked_at`. The logic was also written twice, in `HasPlan` and the view helpers. | [#10](https://github.com/aromaron/tiered/pull/10) |
| Concurrent first use in a period crashed with `RecordInvalid` or `RecordNotUnique` on the usage row, and the same for the grace row. Five of six forked processes failed in the new test. | [#10](https://github.com/aromaron/tiered/pull/10) |
| `current_plan` stayed cached after `reload`. | [#10](https://github.com/aromaron/tiered/pull/10) |
| `tiered_usages.used` allowed NULL, and `used + n` on NULL stays NULL. | [#10](https://github.com/aromaron/tiered/pull/10), new installs only |
| The test schema was hand-written and had drifted from the generator's migrations. The tests now build their tables from the templates. | [#10](https://github.com/aromaron/tiered/pull/10) |
| Every quota, limit and grace message was hardcoded English. They now go through I18n, with `en` and `es-MX`. | [#11](https://github.com/aromaron/tiered/pull/11) |
| `version.rb` said 0.3.0 while the changelog's latest entry was 0.3.1, which was never tagged. | 0.3.2 release |
| The gemspec claimed Ruby 3.0+ and Rails 7.0+, neither of them tested. | 0.3.2 release: Ruby 3.3+, Rails 8.1 |
| In `es-MX` without `rails-i18n`, the in-grace message raised, because it localized the date with the host's `:long` format. Found after 0.3.2 was tagged. The gem now carries its own date format. | 0.3.3 |
| A GitHub Actions workflow and a PR template, against fleet rule CHK-1 and the owner's PR format. | [#8](https://github.com/aromaron/tiered/pull/8) |
| The README installed tag `v0.1.0`, and kept sections on private-gem CI and Railway that don't apply to the fleet (HST-1). | 0.3.2 release |

## Confirmed

- **A plan owner can be an account with members.** `HasPlan` works on any Active Record model, and `quota_limited_by` takes the owner from any association. An account with a single member works the same way (HSE-4). This is covered by `test/tiered/concerns/account_owner_test.rb`, including an STI owner. `ActionGuards` falls back to `current_user`, so an app whose owner is an account sets `config.plan_owner_resolver` or calls `tiered_plan_owner_method`.
- **Messages go through i18n with Spanish.** This is covered by `test/tiered/i18n_test.rb`. Spanish dates need `rails-i18n`, which every fleet app has (GEM-1).

## Written down, not fixed

Each of these is either a design limit or needs a feature or a data migration, so it belongs to T13 or later.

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
- **Periods follow the app's time zone.** Period starts are computed from `Time.current`, so changing `config.time_zone` moves the boundary and splits that period's usage. Fleet apps all use `America/Mexico_City` (TMZ-1).
- **`price` is a bare integer with no currency.** T13 replaces it with Money (D2).
- **The view helpers are now global.** With the engine fixed, `quota_remaining`, `quota_severity`, `quota_message` and `plan_allows?` are in every host view. An app helper with the same name may clash.
- **Only `en` and `es-MX` ship.** An app whose locale is plain `es` gets "Translation missing" for the gem's messages unless it falls back to `es-MX` or adds its own `es` keys.
- **Tested only on Ruby 4.0, Rails 8.1 and SQLite.**
- **GitHub Actions is still enabled in the repo settings.** No workflow is left, so nothing runs.
