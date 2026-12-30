require "test_helper"

class ApplicationSmokeTest < ActionDispatch::IntegrationTest
  test "home is accessible without authentication and loads the frontend assets" do
    get root_url
    assert_response :success
    assert_select "h1", "Spiruline artisanale française, cultivée au pied du Ventoux"
    assert_select "link[rel=stylesheet][href*=bootstrap]"
    assert_select "script[type=importmap]" do |scripts|
      imports = JSON.parse(scripts.first.text).fetch("imports")
      assert imports.key?("bootstrap")
      assert imports.key?("@popperjs/core")
      assert imports.key?("@hotwired/stimulus")
    end
    data = JSON.parse(css_select("script[type='application/ld+json']").sole.text)
    assert_equal [ "https://schema.org", "Organization", "Spiruline Ventoux Luberon" ], data.values_at("@context", "@type", "name")
    assert_equal css_select("link[rel=canonical]").sole["href"], data["url"]
    assert_equal "https://www.spiruline-ventoux-luberon.fr#{css_select('.svl-navbar-logo').sole['src']}", data["logo"]
    assert_select "footer a[href=?]", "mailto:#{data.fetch('email')}", text: data["email"]
  end

  test "health endpoint is available without authentication" do
    get "/up"
    assert_response :success
  end
end
