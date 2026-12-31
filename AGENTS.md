# tiered

Plans, quotas, feature restrictions and subscription state for Rails apps. The
README says what it does; this file is for working on the gem itself.

- The gem knows nothing about the apps that use it: never name one, or an app's
  own rules, in code, comments, docs, commits or PRs.
- Minitest, Conventional Commits and branches, local checks.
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
- Known limits live in `docs/known-limits.md`; planned features
  go in `docs/later.md`, and an item leaves it when it ships. Upgrade steps
  go in the CHANGELOG entry's "Upgrading" note, not the README.
