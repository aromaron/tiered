# tiered

The fleet's plans gem: plans, quotas, feature restrictions and, from T13,
subscription state (fleet decision D4, rule PLN-1). Extracted from RumiPay.

- Follows the fleet standard in `~/Work/fleet/STANDARD.md` where it applies
  to a gem: SQLite, Minitest, Conventional Commits and branches, local checks.
- Run `bin/ci` (RuboCop and the tests) before opening a PR and before merging.
  GitHub Actions is not used.
- Tested on Rails 8.1 and SQLite only. Widen the Rails range in the gemspec
  only after `bin/ci` passes on that version.
- Every user-facing message goes through I18n, under `tiered.*` keys in
  `config/locales/`, with `en` and `es-MX` kept in sync.
- Rows are keyed by the owner's `polymorphic_name`, never `class.name`, so
  STI owners match their `has_many` associations.
- `version.rb`, `Gemfile.lock`, the top CHANGELOG entry, the README install
  tag and the git tag must agree on every release.
- Audit findings and known limits live in `docs/audit.md`; planned features
  go in `docs/later.md`, and an item leaves it when it ships. Upgrade steps
  go in the CHANGELOG entry's "Upgrading" note, not the README.
