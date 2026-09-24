# svlrails

Initial Rails monolith for the future e-commerce replacement of the WordPress/Divi site.

## Stack

- Ruby 3.3.5, Rails 8.1.3.1, PostgreSQL
- Propshaft, Importmap, Turbo and Stimulus
- Bootstrap 5.3.8 and Popper 2.11.8, served locally (see vendor/README.md)
- Devise 5.0.4 with optional User registration/login and a protected admin dashboard
- Simple Form 5.4.1 with Bootstrap 5 wrappers

No React, API-only mode, Pundit, Active Storage engine, business models,
cart, checkout, Stripe, shipping or application mailers are configured.
The Rails meta-gem includes framework dependencies in Gemfile.lock, but
Active Storage is not loaded and has no configuration or tables.
Images will later use image_url strings.

**Customer authentication must never be mandatory to buy.**
Keep public shopping routes accessible to guests. Do not add a global
`authenticate_user!` callback to ApplicationController.

## Local setup

PostgreSQL must be running. By default Rails connects through the local socket
using the operating-system role. That role needs CREATEDB for local setup.
The databases are svlrails_development and svlrails_test.
Standard PGHOST, PGPORT, PGUSER and PGPASSWORD variables can override local
connection settings; never commit database passwords.

```sh
bundle install
bin/rails db:prepare
RAILS_ENV=test bin/rails db:prepare
bin/rails server
```

Open http://localhost:3000. Production uses DATABASE_URL or the generated
svlrails production role and SVLRAILS_DATABASE_PASSWORD configuration.
Production deployment is outside this first step.

## Verification

```sh
bin/rails test
bin/rails test:system
bin/rails zeitwerk:check
bin/rubocop
RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile
bin/rails assets:clobber
```

The integration tests check anonymous home/health access and frontend pins.
The browser test checks Bootstrap CSS, Bootstrap collapse and Stimulus.
Selenium uses headless Chrome and may download Chrome/ChromeDriver on first run.
Clobber removes generated assets so local edits are served again in development.

## Authentication and admin access

The public homepage (`/`) remains accessible without an account. Customer accounts
are optional, and future checkout must support guests. Devise provides registration
at `/users/sign_up`, login at `/users/sign_in`, and account editing at `/users/edit`.
Profile fields are permitted on registration and account updates; `admin` is never
accepted from these requests. The standard Devise forms provide email/password
account management; custom profile forms can be added later.

`User` stores first_name, last_name, email, address, postcode, city and admin.
Admin defaults to false and cannot be null. Devise validates and normalizes email;
a unique PostgreSQL index on lower(email) also prevents case-insensitive duplicates.

`Admin::DashboardController` inherits from `Admin::BaseController`, which first
calls `authenticate_user!`, then checks `current_user.admin?`. Visitors are redirected
to login; signed-in non-admin users receive HTTP 403. Admins see "Admin dashboard"
at `/admin`. Authentication is not required globally. To grant admin access to an
existing, trusted account, use the Rails console:

```ruby
User.find_by!(email: "your-admin@example.com").update!(admin: true)
```

No admin account or password is seeded. Password recovery and confirmation are not
enabled because mailers are outside the current scope.

After pulling these changes, run `bundle install` and `bin/rails db:migrate`.
JSON is constrained to 2.x because Rails 8.1.3.1 passes positional options to
JSON.parse when decoding session cookies, which JSON 3 no longer accepts.

Authentication verification: development and test migrations applied; 14 model and
integration tests / 62 assertions passed. Application boot, database connection,
Zeitwerk eager loading and RuboCop passed.

## Initial creation commands

```sh
rails _8.1.3.1_ new /home/benjamin/code/silicon_vallis/svlrails --database=postgresql --javascript=importmap --skip-active-storage --skip-action-mailer --skip-action-mailbox --skip-action-text --skip-action-cable --skip-active-job --skip-solid --skip-jbuilder --skip-kamal --skip-thruster --no-rc
bundle add devise simple_form
bin/rails generate devise:install
bin/rails generate simple_form:install --bootstrap
curl --fail --location --silent --show-error https://cdn.jsdelivr.net/npm/bootstrap@5.3.8/dist/css/bootstrap.min.css -o app/assets/stylesheets/bootstrap.min.css
curl --fail --location --silent --show-error https://cdn.jsdelivr.net/npm/bootstrap@5.3.8/dist/js/bootstrap.esm.min.js -o vendor/javascript/bootstrap.js
curl --fail --location --silent --show-error https://cdn.jsdelivr.net/npm/@popperjs/core@2.11.8/+esm -o vendor/javascript/popper.js
bin/rails db:prepare
RAILS_ENV=test bin/rails db:prepare
bin/rails test
bin/rails zeitwerk:check
bin/rails assets:precompile
bin/rails server --binding=127.0.0.1 --port=3101
bin/rails test:system
bin/rubocop --format simple
bin/rubocop -a --format simple
RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile
bin/rails assets:clobber
```

Bootstrap assets were wired into the layout, application.js and importmap.rb.
Only unavailable source-map references were removed from vendored distributions.
A public HomeController/index, Bootstrap flash messages and smoke tests were added.
The standard Rails CI, Docker configuration and development/test tools were retained.
Devise and Simple Form generated initializers were formatted with RuboCop.

## Deferred work

Mailer URL and sender settings remain deferred; Action Mailer is disabled.
There are no e-commerce models. The only application table is users.

## Initial verification results

- Development and test PostgreSQL databases created successfully.
- Integration tests: 2 tests, 11 assertions, no failures or errors.
- Zeitwerk eager loading: passed.
- RuboCop: 29 files inspected, no offenses after formatting generated initializers.
- Development and production asset precompilation: passed; generated assets cleaned.
- Local Puma server on port 3101: homepage, /up and frontend assets returned HTTP 200.
  Server stopped after verification.
- Devise and Simple Form Bootstrap wrapper loaded; Active Storage engine disabled.
- Browser test: 1 test, 4 assertions, no failures or errors.
  On Ubuntu 24.04 / WSL, install `libnspr4`, `libnss3` and `libasound2t64`.
  The system test setup retains Selenium's discovered Chrome path so Rails can
  launch the downloaded browser. Bootstrap CSS, collapse and Stimulus are verified.
- No business models, user model or mailers were generated.
- loc_vallis remains unchanged. Initial commit: `rails new`.

## Files created or customized

The entire Rails scaffold is new, including Gemfile/Gemfile.lock, .ruby-version,
Dockerfile, bin scripts, config/database.yml, environment configuration,
GitHub CI, test setup, and the empty database schema.

Custom setup is in:
- app/controllers/application_controller.rb and home_controller.rb
- app/views/layouts/application.html.erb and app/views/home/index.html.erb
- app/assets/stylesheets/bootstrap.min.css
- app/javascript/application.js and config/importmap.rb
- vendor/javascript/bootstrap.js and popper.js, vendor/README.md
- config/routes.rb
- config/initializers/devise.rb, simple_form.rb and simple_form_bootstrap.rb
- config/locales/devise.en.yml and simple_form.en.yml
- lib/templates/erb/scaffold/_form.html.erb
- test/integration/application_smoke_test.rb
- test/application_system_test_case.rb and test/system/frontend_test.rb
- README.md
