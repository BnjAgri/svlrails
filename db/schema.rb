# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_09_200000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "articles", force: :cascade do |t|
    t.text "content"
    t.datetime "created_at", null: false
    t.boolean "html_content", default: false, null: false
    t.string "image_url"
    t.string "legacy_path"
    t.datetime "published_at"
    t.string "slug", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.datetime "wordpress_published_at"
    t.index ["legacy_path"], name: "index_articles_on_legacy_path", unique: true
    t.index ["published_at"], name: "index_articles_on_published_at"
    t.index ["slug"], name: "index_articles_on_slug", unique: true
    t.index ["user_id"], name: "index_articles_on_user_id"
  end

  create_table "checkout_attempts", force: :cascade do |t|
    t.jsonb "commercial_quote_snapshot"
    t.datetime "commercial_quoted_at"
    t.datetime "created_at", null: false
    t.jsonb "customer_draft"
    t.datetime "customer_draft_expires_at"
    t.bigint "order_id"
    t.string "session_digest", null: false
    t.string "token", null: false
    t.datetime "updated_at", null: false
    t.index ["customer_draft_expires_at"], name: "index_checkout_attempts_on_customer_draft_expires_at", where: "(customer_draft_expires_at IS NOT NULL)"
    t.index ["order_id"], name: "index_checkout_attempts_on_order_id", unique: true
    t.index ["token"], name: "index_checkout_attempts_on_token", unique: true
    t.check_constraint "commercial_quote_snapshot IS NULL AND commercial_quoted_at IS NULL OR commercial_quote_snapshot IS NOT NULL AND commercial_quoted_at IS NOT NULL AND jsonb_typeof(commercial_quote_snapshot) = 'object'::text AND commercial_quote_snapshot <> '{}'::jsonb", name: "checkout_attempts_commercial_quote"
  end

  create_table "newsletter_subscriptions", force: :cascade do |t|
    t.string "consent_source", null: false
    t.string "consent_text", null: false
    t.datetime "consented_at", null: false
    t.datetime "created_at", null: false
    t.string "email", limit: 254, null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.datetime "withdrawn_at"
    t.index ["email"], name: "index_newsletter_subscriptions_on_email", unique: true
    t.check_constraint "status = 0 AND withdrawn_at IS NULL OR status = 1 AND withdrawn_at IS NOT NULL", name: "newsletter_status_matches_withdrawal"
  end

  create_table "order_items", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "discount_cents"
    t.bigint "order_id", null: false
    t.bigint "product_id", null: false
    t.string "product_name"
    t.string "product_sku"
    t.integer "quantity", null: false
    t.integer "tax_cents"
    t.integer "tax_rate_bps"
    t.integer "total_excl_tax_cents"
    t.integer "unit_price_cents", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id", "product_id"], name: "index_order_items_on_order_id_and_product_id", unique: true
    t.index ["order_id"], name: "index_order_items_on_order_id"
    t.index ["product_id"], name: "index_order_items_on_product_id"
    t.check_constraint "product_sku IS NULL AND discount_cents IS NULL AND tax_rate_bps IS NULL AND total_excl_tax_cents IS NULL AND tax_cents IS NULL OR product_sku IS NOT NULL AND btrim(product_sku::text) <> ''::text AND discount_cents IS NOT NULL AND tax_rate_bps IS NOT NULL AND total_excl_tax_cents IS NOT NULL AND tax_cents IS NOT NULL AND quantity > 0 AND unit_price_cents >= 0 AND (unit_price_cents::bigint * quantity) <= 2147483647 AND discount_cents >= 0 AND discount_cents <= (unit_price_cents::bigint * quantity) AND tax_rate_bps >= 0 AND tax_rate_bps <= 10000 AND total_excl_tax_cents >= 0 AND tax_cents >= 0 AND (total_excl_tax_cents::bigint + tax_cents) = (unit_price_cents::bigint * quantity - discount_cents)", name: "order_items_commercial_snapshot"
  end

  create_table "order_shipping_holds", force: :cascade do |t|
    t.bigint "blocked_by_id", null: false
    t.datetime "created_at", null: false
    t.bigint "order_id", null: false
    t.datetime "released_at"
    t.bigint "released_by_id"
    t.datetime "updated_at", null: false
    t.index ["blocked_by_id"], name: "index_order_shipping_holds_on_blocked_by_id"
    t.index ["order_id"], name: "index_order_shipping_holds_on_active_order", unique: true, where: "(released_at IS NULL)"
    t.index ["order_id"], name: "index_order_shipping_holds_on_order_id"
    t.index ["released_by_id"], name: "index_order_shipping_holds_on_released_by_id"
    t.check_constraint "released_at IS NULL AND released_by_id IS NULL OR released_at IS NOT NULL AND released_by_id IS NOT NULL AND released_at >= created_at", name: "order_shipping_holds_release_trace"
  end

  create_table "orders", force: :cascade do |t|
    t.string "commercial_version"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.string "currency"
    t.string "customer_email"
    t.string "delivery_commitment"
    t.jsonb "delivery_snapshot"
    t.integer "discount_cents", default: 0, null: false
    t.jsonb "fiscal_snapshot"
    t.datetime "paid_at"
    t.string "pricing_policy_version"
    t.jsonb "promotion_snapshot"
    t.string "quote_digest", limit: 64
    t.bigint "sendcloud_integration_id"
    t.bigint "sendcloud_order_id"
    t.datetime "sent_at"
    t.string "shipping_address"
    t.integer "shipping_cents", default: 0, null: false
    t.string "shipping_city"
    t.string "shipping_first_name"
    t.string "shipping_last_name"
    t.string "shipping_postcode"
    t.integer "status", default: 0, null: false
    t.boolean "stripe_checkout_creation_pending", default: false, null: false
    t.datetime "stripe_checkout_creation_started_at"
    t.string "stripe_checkout_session_id"
    t.string "stripe_payment_intent_id"
    t.integer "subtotal_cents", default: 0, null: false
    t.jsonb "tax_breakdown"
    t.datetime "terms_accepted_at"
    t.text "terms_text"
    t.string "terms_version"
    t.integer "total_cents", default: 0, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["sendcloud_order_id"], name: "index_orders_on_sendcloud_order_id", unique: true
    t.index ["status"], name: "index_orders_on_status"
    t.index ["stripe_checkout_session_id"], name: "index_orders_on_stripe_checkout_session_id"
    t.index ["stripe_payment_intent_id"], name: "index_orders_on_stripe_payment_intent_id"
    t.index ["user_id"], name: "index_orders_on_user_id"
    t.check_constraint "(sendcloud_integration_id IS NULL OR sendcloud_integration_id > 0) AND (sendcloud_order_id IS NULL OR sendcloud_order_id > 0 AND sendcloud_integration_id IS NOT NULL)", name: "orders_sendcloud_reference"
    t.check_constraint "commercial_version IS NULL OR btrim(commercial_version::text) <> ''::text AND pricing_policy_version IS NOT NULL AND btrim(pricing_policy_version::text) <> ''::text AND currency IS NOT NULL AND currency::text = 'EUR'::text AND quote_digest IS NOT NULL AND quote_digest::text ~ '^[a-f0-9]{64}$'::text AND fiscal_snapshot IS NOT NULL AND jsonb_typeof(fiscal_snapshot) = 'object'::text AND delivery_snapshot IS NOT NULL AND jsonb_typeof(delivery_snapshot) = 'object'::text AND tax_breakdown IS NOT NULL AND jsonb_typeof(tax_breakdown) = 'array'::text AND (promotion_snapshot IS NULL OR jsonb_typeof(promotion_snapshot) = 'object'::text) AND subtotal_cents >= 0 AND discount_cents >= 0 AND shipping_cents >= 0 AND discount_cents <= subtotal_cents AND total_cents::bigint = (subtotal_cents::bigint - discount_cents + shipping_cents)", name: "orders_commercial_snapshot"
  end

  create_table "pricing_rules", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.decimal "discount_percent"
    t.integer "fixed_price_cents"
    t.integer "min_amount_cents"
    t.integer "min_quantity"
    t.bigint "product_id"
    t.datetime "updated_at", null: false
    t.index ["product_id"], name: "index_pricing_rules_on_product_id"
  end

  create_table "products", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.string "image_alt"
    t.string "image_url"
    t.text "ingredients"
    t.string "name", null: false
    t.integer "net_weight_grams"
    t.string "packaging_type"
    t.integer "price_cents", null: false
    t.integer "shipping_weight_grams"
    t.text "short_description"
    t.string "sku"
    t.string "slug", null: false
    t.text "storage_instructions"
    t.boolean "temporarily_unavailable", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_products_on_active"
    t.index ["sku"], name: "index_products_on_sku", unique: true
    t.index ["slug"], name: "index_products_on_slug", unique: true
  end

  create_table "promotion_code_redemptions", force: :cascade do |t|
    t.datetime "confirmed_at", null: false
    t.datetime "created_at", null: false
    t.string "customer_email", null: false
    t.integer "discount_cents", null: false
    t.bigint "order_id", null: false
    t.bigint "promotion_code_id", null: false
    t.jsonb "promotion_snapshot", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id"], name: "index_promotion_code_redemptions_on_order_id", unique: true
    t.index ["promotion_code_id", "customer_email"], name: "index_promotion_redemptions_on_code_and_email"
    t.index ["promotion_code_id"], name: "index_promotion_code_redemptions_on_promotion_code_id"
    t.check_constraint "discount_cents >= 0", name: "promotion_redemptions_nonnegative_discount"
  end

  create_table "promotion_codes", force: :cascade do |t|
    t.boolean "active", default: false, null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.decimal "discount_percent"
    t.datetime "ends_at"
    t.integer "fixed_amount_cents"
    t.integer "max_uses"
    t.integer "minimum_subtotal_cents"
    t.boolean "once_per_customer", default: false, null: false
    t.datetime "starts_at"
    t.datetime "updated_at", null: false
    t.index "lower((code)::text)", name: "index_promotion_codes_on_lower_code", unique: true
    t.check_constraint "discount_percent > 0::numeric AND discount_percent <= 100::numeric AND fixed_amount_cents IS NULL OR discount_percent IS NULL AND fixed_amount_cents > 0", name: "promotion_codes_one_discount"
    t.check_constraint "discount_percent IS NOT NULL OR fixed_amount_cents IS NOT NULL", name: "promotion_codes_discount_required"
    t.check_constraint "max_uses IS NULL OR max_uses > 0", name: "promotion_codes_positive_quota"
    t.check_constraint "minimum_subtotal_cents IS NULL OR minimum_subtotal_cents >= 0", name: "promotion_codes_nonnegative_minimum"
    t.check_constraint "starts_at IS NULL OR ends_at IS NULL OR ends_at > starts_at", name: "promotion_codes_valid_period"
  end

  create_table "promotion_reservations", force: :cascade do |t|
    t.datetime "check_after"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.string "customer_email", null: false
    t.integer "discount_cents", null: false
    t.datetime "held_at", null: false
    t.bigint "order_id", null: false
    t.bigint "promotion_code_id", null: false
    t.bigint "promotion_code_redemption_id"
    t.jsonb "promotion_snapshot", null: false
    t.text "reason"
    t.jsonb "release_proof"
    t.datetime "released_at"
    t.datetime "reviewed_at"
    t.string "status", default: "held", null: false
    t.datetime "updated_at", null: false
    t.index ["check_after"], name: "index_promotion_reservations_due_for_check", where: "((status)::text = ANY ((ARRAY['held'::character varying, 'review'::character varying])::text[]))"
    t.index ["order_id"], name: "index_promotion_reservations_on_order_id", unique: true
    t.index ["promotion_code_id", "customer_email"], name: "index_promotion_reservations_on_blocking_email", where: "((status)::text = ANY ((ARRAY['held'::character varying, 'review'::character varying])::text[]))"
    t.index ["promotion_code_id"], name: "index_promotion_reservations_on_promotion_code_id"
    t.index ["promotion_code_redemption_id"], name: "index_promotion_reservations_on_promotion_code_redemption_id", unique: true
    t.check_constraint "(confirmed_at IS NULL OR confirmed_at >= held_at) AND (released_at IS NULL OR released_at >= held_at) AND (reviewed_at IS NULL OR reviewed_at >= held_at)", name: "promotion_reservations_transition_dates"
    t.check_constraint "(status::text = 'confirmed'::text) = (promotion_code_redemption_id IS NOT NULL)", name: "promotion_reservations_confirmed_ledger"
    t.check_constraint "customer_email::text = lower(btrim(customer_email::text)) AND customer_email::text <> ''::text", name: "promotion_reservations_normalized_email"
    t.check_constraint "discount_cents >= 0", name: "promotion_reservations_nonnegative_discount"
    t.check_constraint "jsonb_typeof(promotion_snapshot) = 'object'::text AND promotion_snapshot <> '{}'::jsonb", name: "promotion_reservations_snapshot_object"
    t.check_constraint "released_at IS NULL AND release_proof IS NULL OR released_at IS NOT NULL AND release_proof IS NOT NULL AND jsonb_typeof(release_proof) = 'object'::text AND release_proof <> '{}'::jsonb", name: "promotion_reservations_release_proof"
    t.check_constraint "status::text = 'held'::text AND confirmed_at IS NULL AND released_at IS NULL AND reviewed_at IS NULL AND reason IS NULL OR status::text = 'confirmed'::text AND confirmed_at IS NOT NULL AND released_at IS NULL OR status::text = 'released'::text AND confirmed_at IS NULL AND released_at IS NOT NULL AND reason IS NOT NULL AND btrim(reason) <> ''::text OR status::text = 'review'::text AND confirmed_at IS NULL AND reviewed_at IS NOT NULL AND reason IS NOT NULL AND btrim(reason) <> ''::text", name: "promotion_reservations_state"
  end

  create_table "sendcloud_shipments", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "external_reference", null: false
    t.bigint "order_id", null: false
    t.bigint "parcel_id"
    t.jsonb "request_payload", null: false
    t.string "shipment_id"
    t.string "status", default: "uncertain", null: false
    t.datetime "updated_at", null: false
    t.index ["external_reference"], name: "index_sendcloud_shipments_on_external_reference", unique: true
    t.index ["order_id"], name: "index_sendcloud_shipments_on_order_id", unique: true
    t.index ["shipment_id"], name: "index_sendcloud_shipments_on_shipment_id", unique: true
    t.check_constraint "status::text = 'uncertain'::text AND shipment_id IS NULL AND parcel_id IS NULL OR status::text = 'ready'::text AND shipment_id IS NOT NULL AND parcel_id IS NOT NULL AND parcel_id > 0", name: "sendcloud_shipments_result"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.integer "byte_size", null: false
    t.datetime "created_at", null: false
    t.binary "key", null: false
    t.bigint "key_hash", null: false
    t.binary "value", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.string "concurrency_key", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "error"
    t.bigint "job_id", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "active_job_id"
    t.text "arguments"
    t.string "class_name", null: false
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at"
    t.datetime "updated_at", null: false
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "queue_name", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "hostname"
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.text "metadata"
    t.string "name", null: false
    t.integer "pid", null: false
    t.bigint "supervisor_id"
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.datetime "run_at", null: false
    t.string "task_key", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.text "arguments"
    t.string "class_name"
    t.string "command", limit: 2048
    t.datetime "created_at", null: false
    t.text "description"
    t.string "key", null: false
    t.integer "priority", default: 0
    t.string "queue_name"
    t.string "schedule", null: false
    t.boolean "static", default: true, null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "key", null: false
    t.datetime "updated_at", null: false
    t.integer "value", default: 1, null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "stockists", force: :cascade do |t|
    t.string "address", null: false
    t.string "city", null: false
    t.datetime "created_at", null: false
    t.decimal "latitude", precision: 10, scale: 7
    t.decimal "longitude", precision: 10, scale: 7
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.boolean "visible", default: false, null: false
    t.string "website_url"
    t.check_constraint "(latitude IS NULL) = (longitude IS NULL)", name: "stockists_coordinate_pair"
    t.check_constraint "latitude >= '-90'::integer::numeric AND latitude <= 90::numeric AND longitude >= '-180'::integer::numeric AND longitude <= 180::numeric", name: "stockists_coordinate_bounds"
  end

  create_table "stripe_checkout_attempts", force: :cascade do |t|
    t.string "api_version", null: false
    t.string "builder_version", null: false
    t.jsonb "configuration_snapshot", null: false
    t.datetime "created_at", null: false
    t.string "currency", null: false
    t.datetime "first_sent_at"
    t.integer "generation", null: false
    t.string "idempotency_key", null: false
    t.string "last_error_code"
    t.datetime "last_sent_at"
    t.datetime "nonpayable_at"
    t.jsonb "nonpayment_proof"
    t.bigint "order_id", null: false
    t.bigint "previous_attempt_id"
    t.string "quote_digest", null: false
    t.string "request_digest", null: false
    t.jsonb "request_payload", null: false
    t.datetime "reviewed_at"
    t.datetime "session_recorded_at"
    t.string "status", default: "prepared", null: false
    t.string "stripe_session_id"
    t.integer "total_cents", null: false
    t.datetime "updated_at", null: false
    t.datetime "verified_at"
    t.index ["id", "order_id"], name: "index_stripe_checkout_attempts_on_id_and_order_id", unique: true
    t.index ["idempotency_key"], name: "index_stripe_checkout_attempts_on_idempotency_key", unique: true
    t.index ["order_id", "generation"], name: "index_stripe_checkout_attempts_on_order_id_and_generation", unique: true
    t.index ["order_id"], name: "index_stripe_checkout_attempts_on_order_id"
    t.index ["order_id"], name: "index_stripe_checkout_attempts_one_potential_payment", unique: true, where: "((status)::text <> 'nonpayable'::text)"
    t.index ["previous_attempt_id"], name: "index_stripe_checkout_attempts_on_previous_attempt_id", unique: true
    t.index ["stripe_session_id"], name: "index_stripe_checkout_attempts_on_stripe_session_id", unique: true
    t.check_constraint "(first_sent_at IS NULL) = (last_sent_at IS NULL) AND (first_sent_at IS NULL OR last_sent_at >= first_sent_at) AND (session_recorded_at IS NULL OR session_recorded_at >= first_sent_at) AND (nonpayable_at IS NULL OR nonpayable_at >= first_sent_at)", name: "stripe_checkout_attempts_dates"
    t.check_constraint "btrim(idempotency_key::text) <> ''::text AND btrim(builder_version::text) <> ''::text AND btrim(api_version::text) <> ''::text AND (stripe_session_id IS NULL OR btrim(stripe_session_id::text) <> ''::text)", name: "stripe_checkout_attempts_references"
    t.check_constraint "generation = 1 AND previous_attempt_id IS NULL OR generation > 1 AND previous_attempt_id IS NOT NULL AND previous_attempt_id <> id", name: "stripe_checkout_attempts_generation"
    t.check_constraint "jsonb_typeof(request_payload) = 'object'::text AND request_payload <> '{}'::jsonb AND jsonb_typeof(configuration_snapshot) = 'object'::text AND configuration_snapshot <> '{}'::jsonb", name: "stripe_checkout_attempts_objects"
    t.check_constraint "request_digest::text ~ '^[a-f0-9]{64}$'::text AND quote_digest::text ~ '^[a-f0-9]{64}$'::text", name: "stripe_checkout_attempts_digests"
    t.check_constraint "status::text = 'prepared'::text AND first_sent_at IS NULL AND stripe_session_id IS NULL OR status::text = 'creating'::text AND first_sent_at IS NOT NULL AND stripe_session_id IS NULL OR (status::text = ANY (ARRAY['open'::character varying, 'completed'::character varying]::text[])) AND first_sent_at IS NOT NULL AND stripe_session_id IS NOT NULL AND session_recorded_at IS NOT NULL OR status::text = 'nonpayable'::text AND first_sent_at IS NOT NULL AND stripe_session_id IS NOT NULL AND nonpayable_at IS NOT NULL AND nonpayment_proof IS NOT NULL AND jsonb_typeof(nonpayment_proof) = 'object'::text AND nonpayment_proof <> '{}'::jsonb OR status::text = 'review'::text AND reviewed_at IS NOT NULL AND last_error_code IS NOT NULL", name: "stripe_checkout_attempts_state"
    t.check_constraint "total_cents > 0 AND currency::text = 'EUR'::text", name: "stripe_checkout_attempts_money"
  end

  create_table "stripe_payment_incidents", force: :cascade do |t|
    t.integer "amount_cents", null: false
    t.string "checkout_session_id", null: false
    t.datetime "created_at", null: false
    t.string "currency", null: false
    t.string "event_type", null: false
    t.bigint "order_id", null: false
    t.string "payment_intent_id"
    t.string "reason"
    t.datetime "resolved_at"
    t.string "stripe_event_id", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id", "checkout_session_id"], name: "idx_on_order_id_checkout_session_id_96fb0d2e95"
    t.index ["order_id"], name: "index_stripe_payment_incidents_on_order_id"
    t.index ["stripe_event_id"], name: "index_stripe_payment_incidents_on_stripe_event_id", unique: true
  end

  create_table "stripe_sandbox_notifications", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "identity", null: false
    t.string "notification", null: false
    t.bigint "stripe_sandbox_run_id", null: false
    t.datetime "updated_at", null: false
    t.index ["stripe_sandbox_run_id", "notification", "identity"], name: "stripe_sandbox_notifications_once", unique: true
    t.index ["stripe_sandbox_run_id"], name: "index_stripe_sandbox_notifications_on_stripe_sandbox_run_id"
  end

  create_table "stripe_sandbox_runs", force: :cascade do |t|
    t.string "account_id", null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.string "key_fingerprint", null: false
    t.datetime "operator_confirmed_at", null: false
    t.bigint "order_id"
    t.bigint "product_id", null: false
    t.bigint "promotion_code_id", null: false
    t.text "provenance", null: false
    t.string "reference", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id"], name: "index_stripe_sandbox_runs_on_order_id", unique: true
    t.index ["product_id"], name: "index_stripe_sandbox_runs_on_product_id"
    t.index ["promotion_code_id"], name: "index_stripe_sandbox_runs_on_promotion_code_id"
    t.index ["reference"], name: "index_stripe_sandbox_runs_on_reference", unique: true
    t.check_constraint "reference::text ~ '^SVL-SANDBOX-[a-f0-9]{32}$'::text AND account_id::text ~ '^acct_[A-Za-z0-9]+$'::text AND key_fingerprint::text ~ '^[a-f0-9]{64}$'::text AND length(provenance) > 0", name: "stripe_sandbox_runs_identity"
  end

  create_table "users", force: :cascade do |t|
    t.string "address"
    t.boolean "admin", default: false, null: false
    t.string "city"
    t.datetime "confirmation_sent_at"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "created_at", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "first_name"
    t.string "last_name"
    t.string "postcode"
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.string "unconfirmed_email"
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  create_table "withdrawal_requests", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "name", null: false
    t.datetime "notified_at"
    t.text "purchase_details", null: false
    t.string "submission_key", null: false
    t.datetime "submitted_at", null: false
    t.datetime "updated_at", null: false
    t.index ["submission_key"], name: "index_withdrawal_requests_on_submission_key", unique: true
  end

  add_foreign_key "articles", "users"
  add_foreign_key "checkout_attempts", "orders"
  add_foreign_key "order_items", "orders"
  add_foreign_key "order_items", "products"
  add_foreign_key "order_shipping_holds", "orders"
  add_foreign_key "order_shipping_holds", "users", column: "blocked_by_id"
  add_foreign_key "order_shipping_holds", "users", column: "released_by_id"
  add_foreign_key "orders", "users"
  add_foreign_key "pricing_rules", "products"
  add_foreign_key "promotion_code_redemptions", "orders"
  add_foreign_key "promotion_code_redemptions", "promotion_codes"
  add_foreign_key "promotion_reservations", "orders"
  add_foreign_key "promotion_reservations", "promotion_code_redemptions"
  add_foreign_key "promotion_reservations", "promotion_codes"
  add_foreign_key "sendcloud_shipments", "orders"
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "stripe_checkout_attempts", "orders"
  add_foreign_key "stripe_checkout_attempts", "stripe_checkout_attempts", column: ["previous_attempt_id", "order_id"], primary_key: ["id", "order_id"]
  add_foreign_key "stripe_payment_incidents", "orders"
  add_foreign_key "stripe_sandbox_notifications", "stripe_sandbox_runs"
  add_foreign_key "stripe_sandbox_runs", "orders"
  add_foreign_key "stripe_sandbox_runs", "products"
  add_foreign_key "stripe_sandbox_runs", "promotion_codes"
end
