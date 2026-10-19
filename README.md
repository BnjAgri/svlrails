# svlrails

Rails monolith for the future e-commerce replacement of the WordPress/Divi site.
Authentication, the core business models, a public session cart, guest checkout and Stripe Checkout redirects are implemented.

## Blog

`GET /blog` lists published articles, newest first. `GET /blog/:slug` looks up
an article by its slug. Both queries require `published_at <= Time.current`;
drafts (`published_at: nil`) and scheduled articles return 404 on public detail
pages, including for signed-in admins.

`/admin/articles` provides index, show, new, create, edit, update and delete
actions behind Devise authentication and `current_user.admin?` authorization.
`PATCH /admin/articles/:id/publish` publishes immediately;
`PATCH /admin/articles/:id/unpublish` clears the publication date. The Simple
Form editor can also set a future publication date or clear it for a draft.
Scheduled articles become visible automatically through the public query.

Articles belong to the admin who creates them. Title, slug and author are
required; slugs are normalized to lowercase and uniquely indexed in PostgreSQL.
Content is escaped plain text with paragraphs and line breaks preserved.
Optional images use HTTP/HTTPS URLs. Public article page titles use the article
title; the application layout accepts `content_for :meta_description` for future
SEO additions. Apply the article migration with `bin/rails db:migrate`.

## Stack

- Ruby 3.3.5, Rails 8.1.3.1, PostgreSQL
- Propshaft, Importmap, Turbo and Stimulus
- Bootstrap 5.3.8 and Popper 2.11.8, served locally (see vendor/README.md)
- Devise 5.0.4 with optional User registration/login and a protected admin dashboard
- Simple Form 5.4.1 with Bootstrap 5 wrappers

No React, API-only mode, Pundit, Active Storage engine or shipping integrations are configured. Action Mailer sends order notifications, and Stripe webhooks confirm successful payments.
The Rails meta-gem includes framework dependencies in Gemfile.lock, but
Active Storage is not loaded and has no configuration or tables.
Products store image URLs in an image_url string.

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
bin/rails runner 'Rails.application.eager_load!; ActiveRecord::Base.connection.verify!; puts "Application boot and database connection OK"'
bin/rubocop
RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bin/rails assets:precompile
bin/rails assets:clobber
```

The integration tests check anonymous home/health access and frontend pins.
The browser test checks Bootstrap CSS, Bootstrap collapse and Stimulus.
Selenium uses headless Chrome and may download Chrome/ChromeDriver on first run.
Clobber removes generated assets so local edits are served again in development.

Historical verification after implementing Stripe Checkout (2026-09-24):

- Development and test migrations applied successfully.
- Model, service and integration suite: 75 tests, 583 assertions, no failures, errors or skips.
- Browser suite: 1 test, 4 assertions, no failures, errors or skips.
- Application boot, database connectivity and Zeitwerk eager loading passed.
- Targeted RuboCop checks on Stripe services, controllers, configuration, routes, tests and Gemfile passed.

## Core business models

### Product

Stores `name`, `slug`, `price_cents`, `description`, `image_url` and `active`.
Name, slug and price are required; slug is unique and price must be a nonnegative
integer. Active defaults to true and cannot be null.

`Product` has many `pricing_rules` with `dependent: :destroy`.
The database has a unique index on `slug` and an index on `active`.

### PricingRule

Stores an optional `product_id`, `min_quantity`, `min_amount_cents`,
`discount_percent`, `fixed_price_cents` and `active` (default true, not null).

`PricingRule` optionally belongs to a product. A null `product_id` leaves the rule
available for future cart-level pricing. All pricing fields are optional; when
present, `min_quantity` must be a positive integer, `min_amount_cents` and
`fixed_price_cents` must be nonnegative integers, and `discount_percent` must be
between 0 and 100 inclusive. The product reference is indexed and has a foreign key.
No pricing engine or automatic discount application is implemented.

### Order

`Order` optionally belongs to a user, has many `order_items` with
`dependent: :destroy`, and has many `products` through `order_items`.
The `user_id` column is nullable so guest orders remain possible.

Customer snapshots require `customer_email`, `shipping_first_name`,
`shipping_last_name`, `shipping_address`, `shipping_postcode` and `shipping_city`.
`subtotal_cents`, `discount_cents`, `shipping_cents` and `total_cents` are nonnegative
integers, default to zero and cannot be null.

Status defaults to pending and cannot be null:

| Status | Value |
| --- | --- |
| pending | 0 |
| paid | 1 |
| sent | 2 |
| done | 3 |
| cancelled | 4 |

`stripe_checkout_session_id` and `stripe_payment_intent_id` are optional stored
identifiers. Checkout session creation stores the session ID; verified webhooks store the payment intent ID and paid_at. Optional `paid_at`, `sent_at` and
`completed_at` timestamps are available but are not automatically populated by
status changes. Checkout calculates and stores totals when creating the order;
subsequent model changes do not automatically recalculate them.
Indexes cover `user_id`, `status` and both Stripe identifiers. The user reference
has a foreign key.

### OrderItem

`OrderItem` belongs to an order and a product; both references are required and
have database foreign keys and indexes. `quantity` must be a positive integer and
`unit_price_cents` a nonnegative integer; both columns disallow null.

Product uniqueness within an order is enforced by a model validation and a unique
composite index on `(order_id, product_id)`. The same product can appear in different
orders. `unit_price_cents` stores the actual applied unit price and remains unchanged
when the product's price changes; it must be supplied when creating the item.

### Core model migrations

- `20260924100000_create_products.rb`
- `20260924100001_create_pricing_rules.rb`
- `20260924170000_create_orders.rb`
- `20260924170001_create_order_items.rb`

To update existing development and test databases:

```sh
bin/rails db:migrate
RAILS_ENV=test bin/rails db:migrate
```

Model tests cover required fields, numeric boundaries, defaults, associations,
guest and authenticated orders, enum values, dependent deletion, duplicate slug
and order-item protection (including database enforcement), and stored item prices.

## Session shopping cart

Visitors can add active products from the homepage and manage their cart without
logging in. `SessionCart` is a plain Ruby service; there are no Cart or CartItem
database models or new tables.

| Method | Path | Action |
| --- | --- | --- |
| GET | `/cart` | View cart |
| POST | `/cart/items` | Add product (`product_id`, optional `quantity`, default 1) |
| PATCH / PUT | `/cart/items/:product_id` | Set quantity |
| DELETE | `/cart/items/:product_id` | Remove product |
| DELETE | `/cart` | Clear cart |

`session[:cart]` contains only a mapping of product IDs to integer quantities,
for example `{ "42" => 2 }`. Prices and product details are read from the database
on each request. Repeated additions increment the existing quantity. Additions
require a positive integer; updating to zero removes the item. Negative,
fractional or malformed quantities are rejected. Deleted or inactive products
are removed when the cart is loaded.

The Bootstrap-compatible cart page shows product names, editable quantities,
current unit prices, line totals and the subtotal. Amounts are formatted from
cents with two decimal places. PricingRule discounts, shipping calculations and
payment processing are not applied. The cart links to checkout to create an order.

## Guest checkout

- `GET /checkout/new` displays the public contact and shipping form.
- `POST /checkout` creates a pending order and its items.

From the cart, select **Proceed to checkout** and enter email, first name, last
name, address, postcode and city. Signed-in users receive editable defaults from
their profile; their order is associated with `current_user`. Guest orders have
no user reference. Submitted details are stored as order snapshots without
changing the user's profile.

`CheckoutOrder` validates the raw session cart and uses one database transaction
to lock and read current products, calculate totals, save the order and create its
items. Empty carts, missing or inactive products and invalid quantities are
rejected. Browser-supplied prices, totals, status and user IDs are ignored.
Order items retain the database unit prices applied during checkout. Shipping
and discount are zero, so total equals subtotal for now.

The session cart is cleared only after the transaction succeeds. The visitor is
then redirected to its order page, where a Pay with Stripe button starts payment. On failure, no partial order or items persist; the form
shows errors and retains the submitted details and cart. Following the review
cart link applies the cart's usual removal of unavailable products.

Order creation queues customer/admin notifications but does not mark orders paid or apply pricing rules. Tests cover guests, editable signed-in defaults, snapshots, server prices,
cart retention, invalid carts and rollback after an item fails to save.

### Idempotent order creation (21D)

A server-generated cart generation is kept in the encrypted session. Its
`CheckoutAttempt` has a unique token and a browser-session digest, and can reference
only one order. PostgreSQL locks the attempt while creating the order, its items,
the result association and the two Solid Queue mail jobs in one transaction.
Concurrent submissions wait for this result instead of creating another order.
The product locks and current-price calculation still apply to the first success.

The form carries a hidden `attempt_token` for replaying an older completed form.
Arbitrary new form keys or `Idempotency-Key` headers cannot fork the current cart's
server identity. A token found in another browser session returns 404. Replaying a
completed attempt also requires the same account/guest identity as the saved order;
the token alone never grants guest order access. A normal authentication ID renewal
preserves browser ownership, and a guest may sign in before the initial submission.
No raw session ID is stored in PostgreSQL. Pre-deployment carts use a deterministic
per-session fallback so concurrent requests with an old cookie remain deduplicated.

After success, a retry returns the saved order, even with an empty cart or the
pre-success cookie from a lost response. It does not change prices, addresses,
status, items or notifications. A failed validation or transaction leaves the
attempt unconsumed and the cart retryable; a waiting valid request may then succeed.
Replaying an old completed form preserves any newer shopping cart.

Adding a product to an empty cart starts a new commercial attempt, allowing an
identical later purchase. An explicit add from a stale already-consumed cart also
starts fresh without carrying over the old purchased quantities. Cookie-session
cart edits remain subject to normal concurrent-cookie response ordering; this
change deduplicates validation, not arbitrary simultaneous cart editing.

Apply migration `20261014190000` before the code. Old orders do not need a new
association. Keep completed attempts: deleting them would discard replay protection;
their orders are protected against deletion by the association and foreign key.
A lost/reset browser session cannot redeem a token alone. Existing signed-in order
access remains available through the original ownership checks. Ordinary PostgreSQL
lock waiting applies while the first transaction finishes; an HTTP timeout can be
retried with the same session/form. There are no Stripe calls in order creation.

## Stripe Checkout

The official `stripe` Ruby gem creates hosted Checkout Sessions for existing
pending orders. The `minitest-mock` test dependency stubs all Stripe calls in tests.

Configure environment variables (a local `.env` is supported in development/test):

```dotenv
STRIPE_SECRET_KEY=your_stripe_secret_key
STRIPE_PUBLISHABLE_KEY=your_stripe_publishable_key
# Signing secret for this webhook endpoint:
STRIPE_WEBHOOK_SECRET=your_webhook_signing_secret
```

Alternatively, use Rails credentials under `stripe.secret_key`,
`stripe.publishable_key` and `stripe.webhook_secret`. Environment variables take
precedence. No secrets are committed; `.env*` files are ignored. Restart Rails
after changing configuration. The publishable key is configured for future use;
the server-side hosted redirect only needs the secret key. The webhook endpoint
requires its own signing secret. Missing configuration produces a retry message without changing
payment state.

- `GET /orders/:id`: order summary and confirmation page.
- `POST /orders/:order_id/payment`: create or resume Stripe Checkout, then redirect.
- `GET /orders/:id/cancel_payment`: return to cart with a cancellation message and
  a link to resume the saved order.

Guest access is tied to the latest order ID stored in the Rails session. Signed-in
customers can access their own orders. Knowing an order ID alone does not grant
access. Guest access requires retaining the browser session.

`CreateStripeCheckoutSession` builds EUR line items from persisted OrderItem
quantities and unit prices, ignoring browser prices and later Product price changes.
It attaches `order_id` metadata to the session and payment intent, stores the
Checkout Session ID, reuses open sessions and uses idempotency keys for retries.
Expired sessions may be replaced only after confirming they are unpaid and have
no unresolved PaymentIntent; completed sessions cannot start another payment.
Non-pending orders and inconsistent totals are rejected. Shipping and discounts
must remain zero until Stripe support for these adjustments is implemented.

Stripe success returns to the order page. This page does not claim payment was
confirmed, change status or paid_at, or clear the cart. The existing cart-clearing
step still happens only after successful order creation. A new cart built afterward
is preserved across success and cancel redirects. Payment confirmation remains
pending until a verified webhook confirms that the session is paid.

API reference: [Stripe Checkout Session creation](https://docs.stripe.com/api/checkout/sessions/create?lang=ruby).

## Stripe payment webhooks

Configure a Stripe snapshot event destination pointing to
`POST https://your-host/webhooks/stripe`, subscribed to
`checkout.session.completed` and `checkout.session.async_payment_succeeded`.
Set `STRIPE_WEBHOOK_SECRET` (or Rails credentials `stripe.webhook_secret`) to
that endpoint's signing secret and restart Rails. For local forwarding:

```sh
stripe listen --events checkout.session.completed,checkout.session.async_payment_succeeded --forward-to localhost:3000/webhooks/stripe
```

Use the signing secret printed by the CLI for local testing. It differs from
an endpoint signing secret configured in the Stripe Dashboard.

`stripe trigger checkout.session.completed` creates its own demonstration session,
without this application's `metadata.order_id` and with a USD price. Its expected
response here is **422**, not a local payment confirmation. A matching local order
and persisted session are required; commercial checkout remains closed under 21O-A.
See [the webhook diagnostic and integration test procedure](docs/TICKET_21O_B1.md).

The endpoint uses the official Stripe gem to verify `Stripe-Signature` against
the exact raw body with a 300-second timestamp tolerance before parsing JSON.
It uses an API controller, with no browser authentication, browser compatibility
filter or CSRF token requirement. Browser routes retain their existing protection.

Only sessions with `payment_status: paid` can confirm payment. The handler reads
`metadata.order_id` from the signed payload and checks the saved Checkout Session
ID, payment mode, EUR currency and order total. An unpaid completion is acknowledged;
a later asynchronous success event can confirm the payment.

Within a database transaction and row lock, only a pending order transitions to
paid. The handler sets `paid_at` and stores `stripe_payment_intent_id` when present.
Repeated events leave all order attributes unchanged, including timestamps, and
fulfilled or cancelled orders are not transitioned. Paid events on cancelled
orders are retained as `StripePaymentIncident` records and trigger an admin-only
review notification once per session. The payment workflow queues customer and admin confirmation emails atomically with
the status update, without duplicates when webhook deliveries repeat. Browser success URLs never confirm payment.

Responses:

- `200`: processed, duplicate, unsupported or unpaid event; also unchanged non-pending orders.
- `400`: invalid/missing/expired signature or invalid JSON.
- `422`: malformed event structure, missing/invalid metadata or order/session mismatch.
- `404`: referenced order does not exist.
- `503`: webhook signing secret is not configured.
- Unexpected database failures are not acknowledged as success, allowing Stripe retries.

Webhook integration tests sign local payloads with the official gem and exercise
real signature verification without external Stripe API requests. They cover
payment updates, retries, asynchronous confirmation, payload tampering, invalid
signatures, mismatched orders and ignored events.

## Transactional order emails

Action Mailer is enabled with `OrderMailer` and `deliver_later`. Customer recipients
come from `order.customer_email`; admin messages use `ADMIN_EMAIL` (or Rails
credentials `email.admin`). Set `MAILER_FROM` (or credentials `email.from`) to your
verified sender address. No personal addresses are hardcoded. Missing recipient or
sender configuration raises a delivery error; jobs remain available for inspection
and retry rather than silently dropping an email.

| Mailer method | Trigger | Recipient |
| --- | --- | --- |
| `order_created(order)` | Successful `CheckoutOrder#call` | Customer |
| `new_order(order)` | Successful `CheckoutOrder#call` | Admin |
| `order_paid(order)` | Verified Stripe payment via `OrderWorkflow#mark_paid!` | Customer |
| `admin_order_paid(order)` | Same verified payment | Admin |
| `order_sent(order)` | `OrderWorkflow#mark_sent!` (paid → sent) | Customer |
| `order_done(order)` | `OrderWorkflow#mark_done!` (sent → done) | Customer |
| `order_cancelled(order)` | `OrderWorkflow#cancel!` (pending → cancelled) | Customer |

Plain-text emails include the event message, order ID, persisted item prices and
quantities, total in EUR, customer, shipping address and current status at delivery.
No generic model callback sends email. Use the explicit workflow methods from
trusted server-side/admin code; direct model status updates intentionally do not
send notifications. The admin order detail page displays only valid transition
buttons. PATCH member routes `/admin/orders/:id/cancel`,
`/admin/orders/:id/mark_sent` and `/admin/orders/:id/mark_done` require Devise
authentication and `current_user.admin?`. Invalid transitions return HTTP 422;
repeated actions at the target status leave timestamps and notifications unchanged.
Administrative cancellation now verifies/expires Stripe Checkout before changing
the local status; it does not issue a Stripe refund. See the cancellation and
reconciliation procedure below.
The browser's Stripe cancel URL only returns to the cart and does not cancel an
order or send a cancellation email.

Transitions lock the order row, validate the source status and enqueue only when
a transition occurs. Repeating the same operation does not update timestamps or
queue more mail. Reusing `CheckoutOrder` for an already persisted order is rejected.

### Safe administrative cancellation and payment review (21C)

`OrderWorkflow#cancel!` and Checkout creation share a PostgreSQL session advisory
lock per order. A competing operation fails explicitly and can be retried. Stripe
requests run outside the short SQL transactions used to save state. Webhooks use
the existing row lock: a payment arriving during expiry wins the final state
check and prevents cancellation. Use a direct/session-persistent PostgreSQL
connection; a transaction-pooling proxy is incompatible with these session locks.
Do not wrap these network-facing services in an outer SQL transaction.

Without a Stripe session, a pending order can be cancelled immediately. With a
session, Rails retrieves it, expires an open/unpaid session and retrieves it again.
Cancellation requires an expired/unpaid session with no PaymentIntent, or a
PaymentIntent explicitly confirmed cancelled. A paid/completed/processing or
otherwise ambiguous payment blocks cancellation. API/configuration failures leave
the order pending and queue no cancellation email. Repeating a completed local
cancellation has no further effects.

Checkout creation first persists an uncertainty marker and timestamp, then saves
the returned session ID and clears them. A timeout leaves the marker in place:
cancellation is blocked until the existing creation request has been recovered.
Payment retry uses the same idempotency key and parameters. Automatic recovery is
refused after 23 hours, before Stripe's minimum 24-hour key retention window can
elapse. Do not clear the marker or create another session blindly after that point.

Signed paid events for a cancelled order still require the stored session ID,
expected amount and EUR currency. Each distinct event is durably recorded with its
event ID/type, session, PaymentIntent if supplied, amount, currency and receipt time.
Identical event retries are ignored after recording; different paid events for the
same session are retained without sending another administrative alert. Incident
and notification enqueue share the existing Solid Queue/primary DB transaction.
No client payment email is sent and the order remains cancelled, with no shipping
action or automatic refund. Existing admin pages display the review flag and trace.

For an exception, the owner must inspect Stripe using the recorded IDs, establish
the actual payment/refund outcome, and contact the customer as appropriate. Handle
any refund through a controlled Stripe operation and verify its result before
retrying. Record the external resolution/reference in the operational record.
An explicit trusted console operation may set the relevant incidents' `resolved_at`
after reconciliation; retain the incident rows. No reconciliation endpoint or new
admin permission is introduced. Review flags and queued mail delivery still require
the existing worker/SMTP monitoring.

For a creation with unknown outcome, recover the same request within the safe
window. Beyond it, use Stripe metadata (`order_id`) and logs to locate the original
session and verify its state before a controlled repair of the saved session ID or
uncertainty marker. Do not retry a fresh payment or confirm cancellation until the
remote state is established. This does not retroactively discover unrecorded
sessions or payments from before this change; reconcile historical exceptions in Stripe.

Apply migrations `20261014180000` and `20261014180100` before deploying the code.
Stripe references: [session expiry](https://docs.stripe.com/api/checkout/sessions/expire)
and [idempotent requests](https://docs.stripe.com/api/idempotent_requests).

### Queue and delivery setup

The added `solid_queue` gem stores jobs in the **same database and transaction**
as orders. Run migrations and a separate worker:

```sh
bundle install
bin/rails db:migrate
bin/jobs
# Production worker:
RAILS_ENV=production bin/jobs
```

Keep the worker running alongside the web application. It processes the `mailers`
queue. The migration adds Solid Queue tables to the existing database; no second
database is required. Do not configure a separate Solid Queue connection or enable
`enqueue_after_transaction_commit` on `OrderMailDeliveryJob`: atomic order/job
writes deliberately depend on sharing the primary database connection. A failed
enqueue or transaction rollback leaves neither partial notifications nor a partial
order transition. Persisted jobs survive application restarts.

Development uses file delivery under `tmp/mails`; tests use the in-memory test
transport and make no SMTP requests. Production uses SMTP with:

- `ADMIN_EMAIL` and `MAILER_FROM` (required for delivery, or use credentials above).
- `SMTP_ADDRESS` (defaults to localhost) and `SMTP_PORT` (defaults to 587).
- `SMTP_USERNAME`, `SMTP_PASSWORD`, and optionally `SMTP_DOMAIN`.
- `SMTP_AUTHENTICATION` (defaults to plain); STARTTLS is enabled when available.

Use environment secrets for SMTP credentials. Restart web and worker processes
after configuration changes. Delivery failures are retained by Solid Queue for
operator inspection and retry; no automatic retry policy is configured. Workflow
idempotency prevents duplicate jobs, but SMTP cannot guarantee exactly-once delivery
if a worker fails after the provider accepts a message.

Tests cover every mailer recipient and message, stored prices, enqueued mail methods,
repeated transitions/webhooks, invalid transitions, and real Solid Queue rollback
when an enclosing transaction or a second enqueue fails.

## Authentication and admin access

The public homepage (`/`) remains accessible without an account. Customer accounts
are optional, and checkout supports guests. Devise provides registration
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

Initial administrator provisioning is optional and intended for the site owner.
For a new account, provide `INITIAL_ADMIN_EMAIL` and `INITIAL_ADMIN_PASSWORD`
through a protected execution environment, then run `bin/rails db:seed`.
Devise validates the new credentials. Do not put passwords in source files,
command arguments, shell history or logs. Remove `INITIAL_ADMIN_PASSWORD` from
the environment after provisioning. These variables are separate from the
`ADMIN_EMAIL` recipient used for order notifications.

With neither variable set, seeds explicitly skip administrator provisioning.
A partial configuration for a new account raises an explicit error without
creating an account. If the email already exists (case-insensitive), seeds leave
its email, password and role unchanged, even when a different password is supplied
or the account is not an administrator. Repeated runs never reset credentials or
promote an existing customer. No administrator management interface or database
restriction on the number of administrators is introduced.

Earlier seeds contained a fixed administrator password and reset it on each run.
If those seeds were used, the owner should arrange a password change through the
existing authenticated account settings or a controlled administrative operation.
The old value remains in Git history; removing it from the current file does not
make it private. Do not rerun old revisions' seeds. This change does not rotate
existing credentials or alter production environment variables.
Password recovery and confirmation are not enabled; the mailers currently cover
order notifications only.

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

Pricing engine, shipping-provider integration and
admin CRUD remain deferred. The admin dashboard currently provides access control
only. Mailer URL and sender settings remain deferred; Action Mailer is disabled.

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
- At initial scaffold creation, no business models, user model or mailers were generated.
- loc_vallis remains unchanged. Initial commit: `rails new`.

## Files created or customized

The initial Rails scaffold included Gemfile/Gemfile.lock, .ruby-version, Dockerfile,
bin scripts, config/database.yml, environment configuration, GitHub CI and test setup.
The database schema now includes users, products, pricing_rules, orders and order_items.

Custom setup is in:

- app/models/user.rb, product.rb, pricing_rule.rb, order.rb and order_item.rb
- db/migrate/ and db/schema.rb
- test/models/ and test/fixtures/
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
