require "test_helper"

class ApplicationSmokeTest < ActionDispatch::IntegrationTest
  test "home is accessible without authentication and loads the frontend assets" do
    get root_url
    assert_response :success
    assert_select "h1", "Source naturelle de protéines pour votre vitalité"
    assert_select "link[rel=stylesheet][href*=bootstrap]"
    assert_select "script[type=importmap]" do |scripts|
      imports = JSON.parse(scripts.first.text).fetch("imports")
      assert imports.key?("bootstrap")
      assert imports.key?("@popperjs/core")
      assert imports.key?("@hotwired/stimulus")
    end
  end

  test "health endpoint is available without authentication" do
    get "/up"
    assert_response :success
  end
end
