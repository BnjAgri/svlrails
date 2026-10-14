# Technical and architectural audit

Date: 2026-10-08. Scope: the current repository and local test environment.
Production infrastructure, production data, live Stripe configuration and real
SMTP delivery were not inspected. No WordPress content was imported.

Commercial update, 2026-10-14: the owner has confirmed four catalogue references,
their VAT-inclusive prices, a 5.5% product VAT rate and the Spirathlon recipe.
See [Ticket 21E — commercial reference and architecture recommendations](TICKET_21E.md).
This resolves the business ambiguity over the intended meaning of `price_cents`
(TTC), without changing catalogue records or implementing tax/shipping calculations.
The findings below remain the historical technical snapshot dated above.

## 1. Architecture status

The application follows Rails conventions: namespaced admin controllers inherit
the common authentication/authorization gate; public controllers remain available
to guests; models contain associations and validation; services handle checkout,
Stripe sessions, verified webhooks and explicit order transitions. Zeitwerk eager
loading passes. No architectural rewrite is warranted at this stage.

`SessionCart` stores only product IDs and quantities in the session and reloads
active products and current database prices. `CheckoutOrder` validates the cart,
locks products in ID order, computes prices on the server, writes order/item
snapshots and queues both notifications in one transaction. Login is optional;
`Order.user` is optional and guest checkout is covered by integration tests.
Order customer/address fields are independent of the user's mutable profile.
Stored unit prices are independent of later product price changes.

`CreateStripeCheckoutSession` builds EUR payments from persisted item prices,
checks totals, reuses open sessions, refuses completed sessions and uses an
idempotency key when replacing expired sessions. Network calls occur while
holding the order lock, which increases lock duration under Stripe latency.
`OrderWorkflow` serializes state changes and duplicate actions using row locks.
Only verified payment handling marks an order paid; the admin has explicit
cancellation, shipping and completion actions without a general order update.

Mailer jobs use Solid Queue on the primary database with enqueue deferral
disabled, preserving atomicity between order changes and job insertion. This
does not provide exactly-once SMTP delivery. Emails load current order state at
delivery time and product names remain live references, rather than snapshots.

Public blog queries consistently use the publication scope, including slug
lookup. Drafts and future articles are not exposed even to an admin through
public routes. Content is escaped plain text with paragraph formatting. Admin
article parameters permit editorial fields only; creation assigns the signed-in
admin as author. Future publication works through the query, without a scheduler.

No obvious N+1 exists in the reviewed rendering paths: order pages, payment
session creation and mailers preload products; article indexes preload authors;
the cart loads products in one query. No extra preloads were needed. Public and
admin indexes are unpaginated, which will matter as data grows.

Frontend uses Propshaft, Importmap, Turbo, Stimulus and locally vendored Bootstrap
and Popper. There is no React, Node build pipeline, duplicate bundler or WYSIWYG
dependency. Bootstrap styling/collapse and Stimulus connection pass a real
headless Chrome test. The framework dependencies retained by the Rails meta-gem
are not all loaded; Active Storage, Action Text, Action Cable and Action Mailbox
remain disabled.

## 2. Database status

The schema has foreign keys for articles/users, orders/users, items/orders,
items/products and pricing rules/products. Article authors and item associations
are NOT NULL; order ownership is nullable intentionally. Foreign keys restrict
deletion of referenced users/products, preventing those orphans. Order deletion
through the model destroys its items. Pricing rules may intentionally be global
because their product is optional. Solid Queue child jobs have cascading FKs.

Unique indexes protect product and article slugs, case-insensitive user emails
and the order/product pair. Foreign-key columns, status, publication time and
Stripe IDs are indexed. Stripe IDs have ordinary rather than unique indexes.
Order enum mappings are explicit and stable: pending=0, paid=1, sent=2, done=3,
cancelled=4. Monetary fields are integer cents, NOT NULL, with zero defaults on
order totals; status defaults to pending and product active defaults to true.

Remaining integrity gaps:

- Required order email/address snapshots are validated in Ruby but remain nullable
  in SQL. NOT NULL alone would not reject empty strings.
- SQL has no checks for nonnegative money, positive quantity, known enum values
  or the subtotal/discount/shipping/total relationship. Direct writes can bypass
  the model. Historical values are protected by UI/service boundaries rather
  than immutable columns.
- Monetary columns are signed 32-bit integers. This audit fixed a checkout
  subtotal overflow with a validation error before persistence; wider monetary
  storage remains a possible later schema decision.
- Names/SKUs are not stored on order items, so product renaming changes historical
  display labels even though prices and addresses remain correct.
- Define deletion/anonymization policy before migration: Devise exposes account
  deletion, but users with orders/articles currently encounter foreign-key errors
  rather than a deliberate retention flow. Do not cascade financial history away.

## 3. Security status

Every admin controller inherits Devise authentication followed by a fresh
`current_user.admin?` check. Signup/account parameters exclude `admin`; article
parameters exclude author assignment; checkout excludes prices, status, user ID
and payment timestamps. Transition actions choose a fixed workflow method and
ignore arbitrary financial parameters. Existing tests cover these boundaries.

Customer order access requires either the owning signed-in user or a guest order
whose ID matches the encrypted session's latest checkout ID. Guessing an ID
does not grant access. Guest access is tied to one browser session/latest order;
creating another order or losing the session prevents retrieval of earlier guest
orders. The session cart is not a trusted price source. Browser CSRF protection
is retained; the webhook uses an API controller and authenticates independently.

The webhook verifies the signature over the raw body with timestamp tolerance
before parsing JSON. It checks paid payment status, event type, metadata order ID,
session ID, payment mode, EUR currency and exact persisted total. Row locks
prevent duplicate transitions and mail insertion. Missing secrets fail closed.
Browser success/cancel URLs cannot confirm payment. Stripe redirects use URLs
returned by the server-side Stripe SDK, not a user-supplied return URL.

No plaintext Stripe/private-key secrets were found in the scanned current source.
Tracked-file inspection found no credential decryption key or dotenv file;
encrypted credentials are tracked, and key/env files are ignored. This is not a
certification of Git history, deployed environment variables or production logs.
Sensitive parameter logging is filtered. Production enforces HTTPS/secure cookies.

Deployment hardening remains: configure production Host authorization and the
canonical domain, enable an appropriate CSP, and arrange login/checkout abuse
controls. There is no configured authentication rate limiter/lockable behavior.
The public author's fallback display is their email if first_name is blank;
review author naming before importing editorial accounts.

## 4. Test and tool status

Initial Rails suite: 145 tests, 1,511 assertions, no failures/errors/skips.
Final Rails suite after the overflow fix: **147 tests, 1,522 assertions, no
failures/errors/skips**. The two new regression tests first reproduced one
failure and one error from `ActiveModel::RangeError`, then passed after the fix.
Browser suite: **1 test, 4 assertions, no failures/errors/skips**.

Whole-repository RuboCop: 88 files, no offenses before the fix; all three modified
Ruby files passed afterward. Zeitwerk passed. Whitespace checks passed.
Bundler Audit with a refreshed advisory database reported no vulnerabilities.
Installed Brakeman 8.0.6, run directly, reported zero errors/security warnings.
The normal `bin/brakeman` wrapper exits because its latest-version gate requires
8.1.0; this prevents the configured CI scan from succeeding until tooling is
updated. Importmap Audit reported no vulnerable packages but explicitly skipped
the unversioned local Bootstrap and Popper pins, so it is incomplete for those
vendored assets.

High-value missing coverage:

- Real concurrent webhook/payment/admin requests, including cancellation races.
- Cancelled orders that receive later paid/async-paid events and reconciliation.
- Concurrent/replayed checkout submissions creating duplicate orders.
- Actual browser guest checkout, admin transitions and article CRUD under Turbo.
- CSRF rejection on mutations (ordinary integration tests disable CSRF).
- Session loss/login/logout/replayed-cookie behavior and cart cookie-size limits.
- Account deletion with financial/editorial references; SQL constraint behavior.
- Profile/product mutations preserving snapshots and product labels explicitly.
- SMTP/queue failure recovery and deployment configuration smoke tests; a Stripe
  test-mode integration exercise beyond the local SDK stubs and signed fixtures.

## 5. Remaining risks, in priority order

1. **High: paid-after-cancellation mismatch.** `OrderWorkflow#cancel!` changes only
   the local order, leaving an existing Checkout Session payable. The webhook
   acknowledges paid events on cancelled orders without recording payment.
   Delayed payments can also settle after cancellation. Coordinate expiry and a
   reconciliation/refund policy before taking live payments. Stripe documents
   that explicitly expiring an open session prevents completion:
   https://docs.stripe.com/api/checkout/sessions/expire.
2. **Medium: guest checkout is not idempotent across HTTP requests.** A guard on
   the same service's order object does not protect concurrent submissions that
   each build a new order or replays of old encrypted session cookies. Stripe
   idempotency protects each order's payment creation, not duplicate orders.
3. **Medium: account deletion can error** for users referenced by orders/articles.
   Foreign keys protect data but the user-facing lifecycle policy is unfinished.
4. **Medium: SQL integrity and operational limits.** Constraints noted above,
   unbounded cart line counts/cookie size, permissive quantities, unpaginated
   lists and remote Stripe calls under locks need attention before scale.
5. **Business readiness:** PricingRule exists but checkout applies no discounts;
   shipping and discount are zero, and Stripe submission rejects nonzero values.
   Tax, stock, refunds and email syntax validation are not implemented here.
6. **Operations:** Verify SMTP/from/admin settings, a running `bin/jobs` worker,
   failed-job monitoring, backups/restoration, production secrets and live-mode
   Stripe endpoint configuration. No actual SMTP/live payment delivery was tested.
7. **SEO/content:** Article slugs have normalized, unique public URLs and page
   titles. Product slugs are unique but lack URL-format normalization and there
   is no public product detail route. Article slug edits break existing URLs;
   no historical-slug redirects exist. Plain-text rendering will display imported
   WordPress HTML as text. Canonicals, sitemap, structured data and actual meta
   descriptions are still absent; the layout has a meta-description extension hook.

## 6. Recommended steps before migrating WordPress content

Resolve cancellation/payment reconciliation and checkout duplication first.
Define account retention and database constraints, then repair scan tooling and
validate deployment/queue/mail behavior in staging. Add the high-value concurrent
and browser tests above.

Inventory WordPress URLs, article authors, publication dates/timezones, media,
HTML/block content and product identifiers. Decide HTML sanitization/rendering
and media hosting strategy before importing. Preserve original permalinks or map
them explicitly to stable slugs with tested 301 redirects, including later slug
changes. The current Rails routes are explicit and can accommodate a future
redirect layer, but that layer has not been implemented. Validate slug collisions
and canonical domain handling, then plan backups and a repeatable dry run.

The only runtime change made by this audit is the checkout overflow validation.
The report and two regression tests are added alongside it. No WordPress content
was imported.
