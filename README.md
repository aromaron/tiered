# Tiered

Define and enforce pricing plan limits in your Rails application. Tiered helps you implement tiered pricing with usage quotas, feature restrictions, and period-based limits.

Early-stage gem extracted from a personal project. API may change before 1.0 — pin to a tag if you need stability.

Requires Ruby 3.3 or later and Rails 8.1, and depends on the `money` gem. Tested on SQLite.

Inspired by [pricing_plans](https://github.com/rameerez/pricing_plans) by @rameerez.

## Installation

Install from GitHub, pinned to a tag:

```ruby
gem 'tiered', git: 'https://github.com/aromaron/tiered.git', tag: 'v0.4.1'
```

Then execute:

```bash
bundle install
```

Run the install generator to create the initializer and migrations:

```bash
rails generate tiered:install
rails db:migrate
```

## Configuration

Create an initializer at `config/initializers/tiered.rb`:

```ruby
Tiered.configure do |config|
  # Default plan for new users
  config.default_plan = :free
  
  # Period cycle for per-period quotas (:calendar_month, :calendar_week, :calendar_day,
  # or :billing_month / :billing_year, anchored to the owner's billing date)
  config.period_cycle = :calendar_month
  
  # How to resolve plan owner from controllers
  config.plan_owner_resolver = ->(controller) { controller.send(:current_user) }
end
```

### Defining Plans

Define your pricing tiers in the configuration:

```ruby
Tiered.configure do |config|
  config.plan :free do |plan|
    plan.name "Free"
    plan.description "Perfect for getting started"
    plan.monthly_price 0
    plan.price_string "Free"
    
    # Persistent quotas (counted resources)
    plan.quota :projects, to: 3, type: :persistent,
               scope: ->(user) { user.projects }
    
    plan.quota :team_members, to: 5, type: :persistent,
               scope: ->(user) { user.team_members }
    
    # Per-period quotas (monthly/weekly limits)
    plan.quota :api_calls, to: 1000, type: :per_period
    plan.quota :storage_gb, to: 5, type: :per_period
    
    # Feature restrictions
    plan.restrict :export_format, values: [:csv]
    plan.restrict :support_level, values: [:community]
    
    # Behavior when quota exceeded
    plan.after_quota_policy :block_usage
  end
  
  config.plan :pro do |plan|
    plan.name "Pro"
    plan.description "For growing teams"
    plan.monthly_price 29_00   # in cents, or Money.new(29_00, "USD")
    plan.annual_price 290_00
    plan.price_string "$29/mo"
    
    plan.quota :projects, to: :unlimited, type: :persistent
    plan.quota :team_members, to: 20, type: :persistent,
               scope: ->(user) { user.team_members }
    plan.quota :api_calls, to: 10000, type: :per_period
    plan.quota :storage_gb, to: 100, type: :per_period
    
    plan.restrict :export_format, values: [:csv, :pdf, :excel]
    plan.restrict :support_level, values: [:community, :email, :priority]
    
    plan.after_quota_policy :grace_then_block
    plan.grace_period_days 7
  end
end
```

## Usage

### Prices

Each plan has a monthly price and, optionally, an annual one, given in the currency's minor unit (cents) or as Money, and read back as [Money](https://github.com/RubyMoney/money) (fleet decision D2):

```ruby
plan.monthly_price 800_00
plan.annual_price 8_000_00
plan.currency "MXN"          # optional: else config.currency, else Money.default_currency

plan.monthly_price           # => #<Money 800.00 MXN>
plan.price_for(:annual)      # => #<Money 8000.00 MXN>; nil when the plan has no annual price
plan.monthly_price.format    # format in views, in the current locale
plan.free?                   # no monthly or annual price
```

An app with `money-rails` sets the default currency once in its initializer, and tiered uses it. Reading a price without any currency raises `Tiered::ConfigurationError`. `plan.price` still sets and reads the monthly price in cents, with a deprecation warning, and goes away in 0.5.

### Adding to Your User Model

Include the `HasPlan` concern in your user model:

```ruby
class User < ApplicationRecord
  include Tiered::Concerns::HasPlan
end
```

Now your users have plan-related methods:

```ruby
user = User.first

# Get current plan
user.current_plan        # => Tiered::PlanDefinition
user.plan_key            # => :free

# Check quotas
user.within_quota?(:projects)      # => true/false
user.quota_remaining(:projects)    # => 2
user.quota_percent_used(:projects) # => 33.33

# Check feature restrictions
user.plan_allows?(:export_format, :pdf)  # => false for free tier
user.plan_allows?(:support_level, :email) # => false for free tier

# Assign/change plans
user.assign_plan!(:pro, source: 'stripe')
user.remove_plan!

# Check tier
user.free_tier?  # => true/false
user.paid_tier?  # => true/false
```

### Accounts as Plan Owners

The plan owner can be any Active Record model, such as an account with members. An account with a single member works the same way.

```ruby
class Account < ApplicationRecord
  include Tiered::Concerns::HasPlan
  has_many :members
end

class Member < ApplicationRecord
  include Tiered::Concerns::QuotaLimited
  belongs_to :account

  quota_limited_by :members, plan_owner: :account
end
```

Controller guards default to `current_user` as the owner. When the owner is an account, point them at it:

```ruby
config.plan_owner_resolver = ->(controller) { controller.send(:current_user).account }
```

Rows are keyed by the owner's base class, so STI subclasses (`Organization < Account`) share their parent's rows.

### Enforcing Quotas on Models

Use the `QuotaLimited` concern to enforce limits when creating records:

```ruby
class Project < ApplicationRecord
  include Tiered::Concerns::QuotaLimited

  belongs_to :user

  quota_limited_by :projects,
    plan_owner: :user,
    error_after_quota: "You've reached your project limit. Upgrade to create more."
end
```

### Enforcing in Controllers

Use action guards to protect controller actions:

```ruby
class ApiController < ApplicationController
  include Tiered::Rails::ActionGuards
  
  # Set the plan owner method (defaults to current_user)
  tiered_plan_owner_method :current_user
  
  # Guard specific actions
  guard_action :create, quota: :projects
  guard_action :upload, quota: :storage_gb
  
  # Custom redirect on blocked
  tiered_redirect_on_blocked_limit ->(result) {
    redirect_to pricing_path, alert: result.message
  }
end
```

### Tracking Per-Period Usage

For per-period quotas (like API calls), track usage:

```ruby
# In your API controller
before_action :track_api_usage

private

def track_api_usage
  Tiered::Services::ConsumptionTracker.track(
    current_user,
    :api_calls,
    by: 1
  )
end
```

### Feature Restrictions in Models

Validate feature restrictions in your models:

```ruby
class Report < ApplicationRecord
  belongs_to :user
  
  validate :export_format_allowed
  
  private
  
  def export_format_allowed
    return unless export_format.present?
    
    unless user.plan_allows?(:export_format, export_format.to_sym)
      errors.add(:export_format, "not available on your plan")
    end
  end
end
```

## Subscription State

Each plan owner has a subscription status: `trialing`, `active`, `read_only` or `suspended`. An owner without an assignment row is active on the default plan. Set the trial per app:

```ruby
Tiered.configure do |config|
  config.trial_plan = :pro        # nil: the trial runs on the default plan
  config.trial_length = 30.days
  config.trial_warning = 7.days   # trial_ending? turns true this close to the end
end
```

```ruby
account.start_trial!                 # on trial_plan, ending trial_length from now
account.on_trial?                    # a running trial with a known end
account.trial_days_left              # => 12
account.trial_ending?                # within trial_warning of the end
account.trial_over?                  # trialing, and past the end

account.read_only?                   # read-only, suspended, or a trial past its end
account.writable?

account.request_plan!(:plus)         # the owner asked; account.requested_plan
account.activate_plan!(:plus)        # active, request cleared
account.suspend_plan!
account.change_trial_end!(2.weeks.from_now.end_of_day) # reopens an expired trial; a past end makes it read-only

account.subscription_status          # => :trialing
account.human_subscription_status    # => "Trial" (tiered.statuses.*)
account.quota_overages_for(:plus)    # => { members: 7 } when 7 is over Plus's limit
```

`read_only?` counts a trial past its end before anything else runs. To store that state, expire finished trials from a recurring job:

```ruby
class TrialExpiryJob < ApplicationJob
  def perform = Account.expire_trials   # or Tiered.expire_trials for every owner type
end
```

`assign_plan!` changes the plan and leaves the status alone. `remove_plan!` keeps a read-only or suspended owner in that state, on the default plan, and so does a trial past its end that the job hasn't expired yet.

A quota's `scope:` may return a count instead of a relation, for limits counted across several tables (people on the team plus open invitations).

Show plan names to users with `plan.human_name`, which reads `tiered.plans.<plan_key>` from your locale files and falls back to the plan's `name`.

### Payment Hook

No payment gateway ships yet. When one confirms a payment, it calls:

```ruby
Tiered.payment_confirmed(account, plan_key: :plus, source: "gateway", reference: "pay_123")
```

That activates or renews the plan (active, request cleared; the first activation sets `billing_anchor_at`) and publishes `payment_confirmed.tiered` through `ActiveSupport::Notifications`, with `plan_owner`, `plan_key`, `source`, `assignment` and any extra keywords passed:

```ruby
ActiveSupport::Notifications.subscribe("payment_confirmed.tiered") do |event|
  ReceiptMailer.with(account: event.payload[:plan_owner]).paid.deliver_later
end
```

### Upgrading from 0.3

0.4 adds columns to `tiered_assignments`. Generate only the new migration, then migrate:

```bash
bin/rails generate tiered:upgrade
bin/rails db:migrate
```

Existing rows become `active`.

## Quota Types

### Persistent Quotas

Counted resources that persist until deleted (e.g., projects, team members).

```ruby
plan.quota :projects, to: 5, type: :persistent,
           scope: ->(user) { user.projects }
```

### Per-Period Quotas

Usage limits that reset each period (e.g., API calls, uploads).

```ruby
plan.quota :api_calls, to: 1000, type: :per_period
```

Periods follow `per:` on the quota, else `config.period_cycle`: `:calendar_month`, `:calendar_week`, `:calendar_day`, or one anchored to the owner's billing date, `:billing_month` or `:billing_year`.

```ruby
plan.quota :exports, to: 50, per: :billing_month, type: :per_period
```

A billing period starts at midnight (in `Time.zone`) on the day of `billing_anchor_at`, which the owner's first `activate_plan!` or `Tiered.payment_confirmed` sets. An anchor on the 31st starts on the last day of shorter months. An owner with no anchor yet, such as one on a trial, counts by calendar month or year until it has one.

## After-Quota Policies

Control behavior when quotas are exceeded:

- `:block_usage` - Prevent further usage (default)
- `:grace_then_block` - Allow grace period, then block
- `:just_warn` - Allow usage but return a warning message

```ruby
plan.after_quota_policy :grace_then_block
plan.grace_period_days 7
```

## Advanced Usage

### Custom Quota Checking

```ruby
result = user.quota_check(:api_calls)
result.within_quota?  # => true/false
result.exceeded?      # => true/false
result.remaining      # => 234
result.percent_used   # => 76.6
```

### Programmatic Plan Assignment

```ruby
# Assign with source tracking
user.assign_plan!(:pro, source: 'stripe_subscription_123')

# The current assignment (one per owner) and where it came from
user.tiered_assignments.first&.source

# Remove plan (falls back to default)
user.remove_plan!
```

### View Helpers

```erb
<% if current_user.within_quota?(:projects) %>
  <%= link_to "New Project", new_project_path %>
<% else %>
  <p>Upgrade to create more projects</p>
<% end %>

<%= tiered_quota_meter(quota: :storage_gb, plan_owner: current_user) %>
```

## Messages and Locales

Every message the gem produces goes through I18n under `tiered.messages.*`. The gem ships `en` and `es-MX` in `config/locales/`, which the engine loads. Dates in Spanish need `rails-i18n`.

Name your quotas for users in your own locale files. Without a name, the key is shown:

```yaml
es-MX:
  tiered:
    quotas:
      members: integrantes
```

The `quota_limited_by` validation adds `:quota_exceeded` to `:base`, with `quota`, `current` and `limit`. Override it through the usual Active Record lookup (`activerecord.errors.models.<model>.quota_exceeded`), or pass `error_after_quota:` a string, a symbol or a proc.

## Testing

Configure test-specific plans in your test helper:

```ruby
# test/test_helper.rb
Tiered.configure do |config|
  config.plan :test do |plan|
    plan.name "Test"
    plan.quota :projects, to: 100, type: :persistent,
               scope: ->(user) { user.projects }
  end
end
```

## Development

After checking out the repo, run `bin/setup` to install dependencies. You can also run `bin/console` for an interactive prompt.

Run `bin/ci` (RuboCop and the tests) before opening a pull request and before merging. Nothing runs on GitHub.

To release, bump `lib/tiered/version.rb`, run `bundle install` so `Gemfile.lock` follows, move the changelog's Unreleased entries under the new version, and tag the merged commit `v<version>`.

## Known Limits

[docs/audit.md](docs/audit.md) lists what the 0.3 audit fixed and what it left as known limits. Among them: checking a quota and tracking usage are separate steps, so concurrent requests can overrun a per-period limit, and `quota_limited_by` blocks at the limit whatever the plan's `after_quota_policy`.

## Later

Planned, not built.

Left out of fleet roadmap task T13:

- The payment gateway itself (T16): payment records, a paid-through date and what happens when a renewal fails.
- Controller guards that refuse writes for a read-only owner. Apps check `read_only?` themselves for now.
- Removing the deprecated `plan.price` (0.5), and moving `price_string` to formatted Money or the app's locale files.

From the audit:

- An atomic "consume if within the limit" for per-period quotas, so concurrent requests can't overrun a limit.
- Applying `after_quota_policy` (grace, warn) to `quota_limited_by` validations, not only to controller guards.
- More than one `quota_limited_by` on the same model.
- Failing loudly at boot when `default_plan` names a plan that isn't configured.
- Dropping the unused `tiered_quota_states` warning columns, with a migration for existing apps.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/aromaron/tiered.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
