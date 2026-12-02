require "test_helper"

class RecipeNoindexTest < ActiveSupport::TestCase
  test "noindex applies to public pages and redirects on the configured host only" do
    app = ->(env) do
      status = env["PATH_INFO"] == "/legacy" ? 301 : 200
      [ status, { "content-type" => "text/html" }, [ "Public content" ] ]
    end
    client = Rack::MockRequest.new(RecipeNoindex.new(app, "preview.example.test"))

    [ [ "/", 200 ], [ "/legacy", 301 ] ].each do |path, status|
      preview = client.get(path, "HTTP_HOST" => "preview.example.test")
      assert_equal status, preview.status
      assert_equal "noindex, nofollow", preview["x-robots-tag"]

      commercial = client.get(path, "HTTP_HOST" => "www.example.test", "HTTP_X_FORWARDED_HOST" => "preview.example.test")
      assert_equal status, commercial.status
      assert_nil commercial["x-robots-tag"]
    end
  end
end
