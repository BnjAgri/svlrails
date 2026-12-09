require "test_helper"
require "csv"

class NewsletterSubscriptionsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "the exported link confirms withdrawal without an account and a new agreement can reactivate the address" do
    subscription = NewsletterSubscription.subscribe_from_order!("  ADRESSE@example.test  ")
    assert_equal "adresse@example.test", subscription.email
    original_agreement = subscription.consented_at
    sign_in users(:admin)
    get export_admin_newsletter_subscriptions_path
    assert_response :success
    link = URI.parse(export_rows.sole.fetch("url_desinscription"))
    sign_out users(:admin)

    get link.request_uri
    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
    assert_select "button", "Confirmer ma désinscription"
    assert_not_includes response.body, subscription.email
    assert subscription.reload.active?
    token = css_select("input[name=token]").sole["value"]

    withdrawn_at = nil
    travel 1.day do
      post newsletter_unsubscribe_path, params: { token: token }
      assert_response :see_other
      follow_redirect!
      assert_select "p", "Votre désinscription est confirmée."
      assert subscription.reload.withdrawn?
      assert_equal original_agreement, subscription.consented_at
      assert_in_delta Time.current.to_f, subscription.withdrawn_at.to_f, 0.01
      withdrawn_at = subscription.withdrawn_at
    end
    travel 25.hours do
      post newsletter_unsubscribe_path, params: { token: token }
      assert_response :see_other
      assert_equal withdrawn_at, subscription.reload.withdrawn_at

      assert_no_difference "NewsletterSubscription.count" do
        NewsletterSubscription.subscribe_from_order!("ADRESSE@example.test")
      end
      assert subscription.reload.active?
      assert_nil subscription.withdrawn_at
      assert_operator subscription.consented_at, :>, original_agreement
      post newsletter_unsubscribe_path, params: { token: token }
      assert_response :not_found
      assert subscription.reload.active?
    end
  end

  test "only administrators can list and export active subscriptions" do
    active = NewsletterSubscription.subscribe_from_order!("=test@example.test")
    withdrawn = NewsletterSubscription.subscribe_from_order!("retire@example.test")
    NewsletterSubscription.withdraw_from_token(withdrawn.generate_token_for(:unsubscribe))

    get admin_newsletter_subscriptions_path
    assert_redirected_to new_user_session_path
    get export_admin_newsletter_subscriptions_path
    assert_redirected_to new_user_session_path
    sign_in users(:customer)
    get admin_newsletter_subscriptions_path
    assert_response :forbidden
    get export_admin_newsletter_subscriptions_path
    assert_response :forbidden

    sign_in users(:admin)
    get admin_root_path
    assert_select "a[href=?]", admin_newsletter_subscriptions_path, "Newsletter"
    get admin_newsletter_subscriptions_path
    assert_response :success
    assert_select "p", "Abonnements actifs (1)"
    assert_select "tbody tr", count: 1
    assert_select "tbody th", active.email
    assert_select "a[href=?]", export_admin_newsletter_subscriptions_path, "Exporter les abonnés en CSV"
    assert_equal "private, no-store", response.headers["Cache-Control"]
    get export_admin_newsletter_subscriptions_path
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert response.body.start_with?("\uFEFF")
    assert_not_includes response.body, withdrawn.email
    row = export_rows.sole
    assert_equal "'#{active.email}", row["email"]
    assert_equal active.consented_at.utc.iso8601, row["date_accord"]
    assert_equal active.consent_source, row["source_accord"]
    assert_match %r{\Ahttps?://[^/]+/newsletter/desinscription\?token=}, row["url_desinscription"]
  end

  test "an invalid withdrawal link cannot change an active subscription" do
    subscription = NewsletterSubscription.subscribe_from_order!("abonne@example.test")
    get newsletter_unsubscribe_path(token: "invalid")
    assert_response :not_found
    post newsletter_unsubscribe_path, params: { token: "invalid" }
    assert_response :not_found
    assert subscription.reload.active?
  end

  private

  def export_rows
    CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true, col_sep: ";")
  end
end
