require "test_helper"

class PwaTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "the storefront links to an installable manifest and local icons" do
    get root_path
    assert_select "link[rel=manifest][crossorigin=use-credentials][href=?]", pwa_manifest_path
    assert_select "link[rel=apple-touch-icon][href^='/assets/']"
    assert_select "meta[name=svl-service-worker][content=?]", pwa_service_worker_path

    get pwa_manifest_path
    assert_response :ok
    manifest = response.parsed_body
    assert_equal "Spiruline Ventoux Luberon", manifest.fetch("name")
    assert_equal "/", manifest.fetch("id")
    assert_equal "/", manifest.fetch("scope")
    assert_equal "/", manifest.fetch("start_url")
    assert_equal "standalone", manifest.fetch("display")
    assert_equal %w[192x192 512x512], manifest.fetch("icons").map { |icon| icon.fetch("sizes") }
    manifest.fetch("icons").each do |icon|
      assert_match %r{\A/assets/}, icon.fetch("src")
      get icon.fetch("src")
      assert_response :ok
      assert_equal "image/png", response.media_type
    end

    get pwa_service_worker_path
    assert_response :ok
    assert_equal "text/javascript", response.media_type
    assert_no_match(/caches\.|\.clone\(/, response.body)
  end

  test "cart, checkout, token pages and back office responses forbid storage" do
    [ cart_path, commercial_checkout_path, status_commercial_checkout_path(return: "success", session_id: "cs_test_example"),
      user_confirmation_path(confirmation_token: "sample"), newsletter_unsubscribe_path(token: "sample") ].each do |path|
      get path
      assert_includes response.headers.fetch("Cache-Control"), "no-store", path
      assert_equal 403, response.status if path == commercial_checkout_path
    end

    sign_in users(:admin)
    get admin_orders_path
    assert_response :ok
    assert_includes response.headers.fetch("Cache-Control"), "no-store"
    assert_select "meta[name=turbo-cache-control][content=no-cache]"
  end
end
