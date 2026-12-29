require "test_helper"
require "minitest/mock"

class UmamiJobTest < ActiveSupport::TestCase
  test "disabled outside production and on recipe hosts" do
    assert_nil UmamiJob.website
    assert_nil UmamiJob.website("recipe.example.org")
  end

  test "production activates on the canonical host unless recipe protection is enabled" do
    config = { "APP_HOST" => UmamiJob::HOST, "UMAMI_WEBSITE_ID" => "fixture",
      "RECIPE_ACCESS_ENABLED" => "false", "RECIPE_ACCESS_USERNAME" => "unused-fixture" }
    Rails.stub(:env, ActiveSupport::EnvironmentInquirer.new("production")) do
      ENV.stub(:[], ->(key) { config[key] }) do
        assert_equal "fixture", UmamiJob.website
        assert_nil UmamiJob.website("recipe.example.org")

        config["RECIPE_ACCESS_ENABLED"] = "true"
        assert_nil UmamiJob.website
        config["RECIPE_ACCESS_ENABLED"] = "false"
        config["RECIPE_NOINDEX_HOST"] = UmamiJob::HOST.upcase
        assert_nil UmamiJob.website
        config["RECIPE_NOINDEX_HOST"] = "recipe.example.org"
        assert_equal "fixture", UmamiJob.website
        config.delete("UMAMI_WEBSITE_ID")
        assert_nil UmamiJob.website
      end
    end
  end

  test "an unavailable gateway receives only the server event and does not interrupt settlement" do
    calls = []
    http = Object.new
    http.define_singleton_method(:post) do |path, body, headers|
      calls << [ path, headers.fetch("User-Agent"), JSON.parse(body) ]
      raise Net::ReadTimeout
    end
    UmamiJob.stub(:website, "fixture") do
      Net::HTTP.stub(:start, ->(*args, &block) { block.call(http) }) do
        UmamiJob.perform_now("purchase", 7890)
      end
    end
    assert_equal [ "/api/send", "Mozilla/5.0 (Server)", { "type" => "event", "payload" => {
      "website" => "fixture", "hostname" => UmamiJob::HOST, "url" => "/commande",
      "name" => "purchase", "tag" => "server", "data" => { "amount_eur" => 78.9 }
    } } ], calls.sole
  end
end
