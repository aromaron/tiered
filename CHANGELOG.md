# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.4.2] - 2026-12-19

### Changed
- The README keeps only setup, configuration and use. The 0.3 to 0.4 upgrade steps are in the 0.4.0 entry's "Upgrading" note, and planned work is in `docs/later.md`. No code changes.

## [0.4.1] - 2026-12-18

### Fixed
- `remove_plan!` on a trial past its end, before the expiry job ran, deleted the assignment and made the owner writable again. It now keeps the owner read-only on the default plan, as it does for read-only and suspended owners.
- The 0.4.0 upgrade note said `tiered:install --skip`, which writes the create migrations again in an app whose earlier migrations have other names (benchybill's came from `plan_pay`). The new `tiered:upgrade` generator writes only the migrations added since 0.3.
- A subscription change that lost the race to create the owner's row retried only on the unique index, not on the uniqueness validation. It now retries on both.

## [0.4.0] - 2026-12-18

Subscription state, trials, Money prices and billing periods (fleet roadmap task T13), so an app can configure everything gruvex's `Account::Plan` does.

### Added
- Subscription state on the assignment (fleet roadmap task T13): `trialing`, `active`, `read_only` or `suspended`, a string-backed enum with a trial end, a requested plan and a billing anchor. Plan owners get `start_trial!`, `on_trial?`, `trial_over?`, `trial_days_left`, `trial_ending?`, `read_only?`, `writable?`, `request_plan!`, `activate_plan!`, `suspend_plan!`, `change_trial_end!`, `expire_trial!` and `subscription_status`. An owner without an assignment is active.
- Trial plan, length and warning window per app: `config.trial_plan`, `config.trial_length` (30 days), `config.trial_warning` (7 days).
- `Owner.expire_trials` and `Tiered.expire_trials`, for a recurring job. `read_only?` already counts a trial past its end.
- `Tiered.payment_confirmed`, the hook a payment gateway calls: it activates or renews the plan and publishes `payment_confirmed.tiered`.
- `quota_overages_for(plan_key)`: the persistent quotas an owner is over on another plan.
- Status labels under `tiered.statuses.*` in `en` and `es-MX`, and `PlanDefinition#human_name` from `tiered.plans.<plan_key>`.
- A quota `scope:` may return a count instead of a relation.
- Periods anchored to the billing date: `per: :billing_month` or `:billing_year`, or the same as `config.period_cycle`. They start on the day of the owner's `billing_anchor_at` and fall back to the calendar month or year until it is set. Checking and tracking share one owner-aware period lookup.

- Monthly and annual prices per plan as Money (fleet decision D2): `monthly_price`, `annual_price`, `price_for(:monthly | :annual)`, `currency` and `free?`. Prices are given in cents or as Money; the currency is the plan's, else `config.currency`, else `Money.default_currency`. tiered now depends on the `money` gem (`~> 7.0`), the library `money-rails` wraps.

### Changed
- `free_tier?` reads `free?`: a plan with an annual price only is no longer free.
- `remove_plan!` keeps a read-only or suspended owner in that state, on the default plan, instead of deleting the row.

### Deprecated
- `plan.price`: use `plan.monthly_price`. It still sets and reads the monthly price in cents, and is removed in 0.5.

### Upgrading
0.4 adds columns to `tiered_assignments` (migration `add_subscription_state_to_tiered_assignments`). Generate only the new migration with the `tiered:upgrade` generator, added in 0.4.1, then migrate:

```bash
bin/rails generate tiered:upgrade
bin/rails db:migrate
```

Existing rows become `active`.

## [0.3.3] - 2026-12-17

### Fixed
- A second `enforce` call inside a grace period raised `I18n::MissingTranslationData` in `es-MX` when the host app had no `rails-i18n`, because the end date used the host's `:long` date format. The gem now formats that date itself (`tiered.messages.grace_until_date_format`): "December 25, 2026" in English, numeric `25/12/2026` in Spanish.
- 0.3.2 changed the `:just_warn` message to "Warning: Quota exceeded for …". It is back to the quota check's message ("Quota exceeded: 1/1"), as in 0.3.1.
- The README's Pro plan example had a persistent quota without a `scope:`, which raises.

### Changed
- 0.3.2's note that English text was unchanged missed one message: when a plan has no quota for a key, the enforcer's message reads "No quota defined for <quota>" instead of "No quota defined".

## [0.3.2] - 2026-12-17

The audit release (fleet roadmap task T12). Every finding, including what is written down rather than fixed, is in [docs/audit.md](docs/audit.md).

### Fixed
- `Tiered::Engine` was never defined: inside `module Tiered`, `Rails::Engine` resolved to the gem's own `Tiered::Rails` namespace. Host apps got no view helpers, no `tiered/` partials and no engine initializers. The engine now loads, so the view helpers (`tiered_quota_alert`, `tiered_quota_meter`, `quota_remaining`, `quota_percent_used`, `quota_severity`, `quota_message`, `plan_allows?`) are available in every host view. An app that defines helpers with the same names should check which one wins.
- Rows were keyed by the owner's `class.name`, while the `has_many` associations look rows up by the base class (`polymorphic_name`). For an STI owner (`Organization < Account`) the associations found nothing and `dependent: :destroy` left the rows behind. All lookups now go through the polymorphic association. **Upgrade note:** an app with STI plan owners must update `plan_owner_type` in `tiered_assignments`, `tiered_quota_states` and `tiered_usages` to the base class name.
- A persistent quota set to `to: :unlimited` without a `scope:` raised `Scope required`, though the README's own example does this. It is now unlimited.
- The grace period never reset. Once `exceeded_at` was set, a later overage (in another period, or after dropping back under the limit) was judged against the first one and blocked at once. Returning within the quota now clears the grace state.
- `quota_severity` read `blocked_at`, which only the next `enforce` call set, so it reported `:grace` after the grace period had ended. Severity now compares against the grace end, in one place (`QuotaEnforcer.severity`) shared by `HasPlan` and the view helpers.
- Concurrent first use in a period crashed with `RecordInvalid` or `RecordNotUnique` when two processes created the same `tiered_usages` row, and the same for the grace-period row. The loser now reads the winner's row. Covered by a test that forks processes against a file-backed SQLite database.
- `current_plan` stayed cached after `reload`.
- New installs get `tiered_usages.used` as `null: false`; `used = used + n` on a NULL gave NULL.
- `version.rb` still said 0.3.0 after the 0.3.1 entry below. The version, lockfile, changelog, README and tag now agree on 0.3.2.

### Changed
- Every user-facing message goes through I18n, under `tiered.messages.*`, with `en` and `es-MX` shipped in `config/locales/`. The engine loads them. English text is unchanged, except that the grace-period end date is now shown with `I18n.l(date, format: :long)` instead of `Time#to_s`. Quota names can be translated under `tiered.quotas.<quota_key>`.
- The default `quota_limited_by` error is `errors.add(:base, :quota_exceeded, quota:, current:, limit:)`, found through the usual Active Record lookup (`activerecord.errors.messages.quota_exceeded`), so an app can override it per model. `error_after_quota:` still wins and now also accepts a Symbol.
- The test suite builds its tables from the install generator's migration templates, so it runs against the schema apps get.
- The supported range is narrowed to what is tested: Ruby 3.3 or later, Rails 8.1 (`>= 8.1, < 8.2`), SQLite. The gem was tested on Ruby 4.0 with Rails 8.1.3 and 8.1.4.1.
- Checks run locally with `bin/ci` (RuboCop and the tests). The GitHub Actions workflow is gone.

## [0.3.1] - 2026-05-28

Never tagged: `version.rb` was not bumped. These changes first ship tagged in 0.3.2.

### Fixed
- `rails generate tiered:install` produced doubled timestamp prefixes in migration filenames (e.g. `20260528_20260528_create_tiered_assignments.rb`). Migration destination paths no longer include a manual prefix — `ActiveRecord::Generators::Migration` handles timestamping automatically.
- UUID auto-detection in the install generator always returned `false` because `Rails` inside `module Tiered::Rails` resolved to the gem's own namespace. Fixed by using the absolute constant `::Rails`.

### Changed
- Install generator auto-detects UUID primary keys from `Rails.application.config.generators` and emits `id: :uuid` / `type: :uuid` in migrations when detected. Pass `--uuid` or `--no-uuid` to override.
- All compound indexes in generated migrations now carry explicit `name:` values (short `idx_` prefix) to avoid PostgreSQL's 63-character limit and ensure predictable names across apps.
- Removed the PostgreSQL-only partial index (`WHERE exceeded_at IS NOT NULL`) from the `tiered_quota_states` migration template — replaced with a plain index that works on all adapters.

## [0.3.0] - 2026-05-27

### Breaking Changes
- `quota_limited_by` kwarg renamed: `count_scope:` → `scope:` (consistent with the plan DSL's `scope:` kwarg).
- `:billing_cycle` removed from `PeriodCalculator` — it was identical to `:calendar_month`. Use `:calendar_month` instead.
- `Tiered::Railtie` replaced by `Tiered::Engine`. Direct references to `Tiered::Railtie` must be updated.
- `guard_action` dropped the undocumented `plan_owner:` keyword argument (it was accepted but never used).

### Added
- `app/views/tiered/_quota_alert.html.erb` and `_quota_meter.html.erb` — host apps can override by placing replacement files under their own `app/views/tiered/`.
- RuboCop (`rubocop`, `rubocop-minitest`, `rubocop-rails`) with `.rubocop.yml`; lint CI job added.
- SimpleCov coverage reporting (90% line coverage baseline).

### Changed
- `Float::INFINITY` replaces the `:unlimited` symbol sentinel throughout. `quota[:to]` is now always numeric; `Result#unlimited?` checks `limit == Float::INFINITY`. The DSL still accepts `to: :unlimited` and normalizes it at definition time.
- `Railtie` promoted to `Engine` — `app/views` is automatically added to the host app's view path, enabling partial overrides.
- `tiered_quota_alert` and `tiered_quota_meter` now render ERB partials instead of building HTML inline in Ruby.
- CSS class names corrected from `plan-pay-quota-alert` / `plan-pay-quota-meter` to `tiered-quota-alert` / `tiered-quota-meter`.
- `guard_action` installs a direct `before_action` block; the `method_missing` dispatch is removed.

## [0.2.0] - 2026-05-26

### Fixed
- `quota_severity` returned `:warning` for `:block_usage` policy due to a dead expression discarding the policy value. Now correctly returns `:blocked`.
- `QuotaChecker.check` created a `tiered_usages` row as a side effect on every read. Checks are now read-only; row creation is confined to `ConsumptionTracker.track`.
- `Usage.increment!` used read-modify-write, causing lost increments under concurrent requests. Replaced with an atomic `update_all('used = used + ?')` via `Usage.bump`.
- Model autoload now uses `ActiveSupport.on_load(:active_record)` so models load after AR is fully initialized during Rails boot.

### Changed
- `ConsumptionTracker.track` keyword argument renamed from `amount:` to `by:` (matches documented API).
- `quota_limited_by` removed undocumented `to:` and `per:` kwargs that were silently discarded.
- `guard_action` removed unused `_tiered_guards` class attribute storage.

### Removed
- Dead configuration attributes: `payment_processor`, `trial_period_days`, `downgrade_policy`, `event_handlers`, `message_builder` (declared but never read anywhere).
- `warning_thresholds` from plan DSL (accepted but never read).
- `Tiered::Validators::CountValidator`, `FeatureValidator`, `HistoryValidator` — no callers exist; quota enforcement is handled by `QuotaLimited` and `QuotaEnforcer`.

### Renamed
- Gem renamed from `plan_pay` to `tiered`. Module: `Tiered`. Tables: `tiered_assignments`, `tiered_quota_states`, `tiered_usages`. Generator: `rails generate tiered:install`.

## [0.1.0] - 2026-03-04

### Added
- Plan definition DSL (`Tiered.configure { |c| c.plan(:free) { ... } }`) supporting persistent and per-period quotas, feature restrictions, and after-quota policies (`:block_usage`, `:grace_then_block`, `:just_warn`).
- `Tiered::Concerns::HasPlan` — mixin for owner models (User, Team) providing `current_plan`, `within_quota?`, `quota_remaining`, `quota_percent_used`, `assign_plan!`, `remove_plan!`, `free_tier?`, `paid_tier?`, `quota_severity`, `quota_message`.
- `Tiered::Concerns::QuotaLimited` — mixin for resource models with `quota_limited_by` macro that adds a `before_validation` quota check on create.
- `Tiered::Rails::ActionGuards` — controller concern with `guard_action :create, quota: :projects` that installs a `before_action` enforcing quota policy.
- `Tiered::Rails::ViewHelpers` — auto-mixed into ActionView via Railtie; provides `tiered_quota_alert`, `tiered_quota_meter`, `quota_remaining`, `quota_percent_used`, `quota_severity`, `quota_message`, `plan_allows?`.
- `Tiered::Services::ConsumptionTracker.track` for incrementing per-period usage counters.
- `Tiered::Services::QuotaChecker.check` returning a `Result` value object (`within_quota?`, `remaining`, `percent_used`, `unlimited?`).
- `Tiered::Services::QuotaEnforcer.enforce` applying the plan's after-quota policy.
- `Tiered::Services::PlanResolver` for resolving and assigning plans to owners.
- `rails generate tiered:install` — copies initializer template and three migrations (`tiered_assignments`, `tiered_quota_states`, `tiered_usages`).
- MIT license. Extracted from RumiPay.
