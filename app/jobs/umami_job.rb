require "net/http"

class UmamiJob < ActiveJob::Base
  HOST = "www.spiruline-ventoux-luberon.fr"

  def self.website(host = HOST)
    return unless Rails.env.production? && host == HOST && ENV["APP_HOST"] == HOST
    return if HOST.casecmp?(ENV["RECIPE_NOINDEX_HOST"].to_s) || ENV["RECIPE_ACCESS_ENABLED"] == "true"

    ENV["UMAMI_WEBSITE_ID"].presence
  end

  def self.record(name, amount_cents)
    return unless website

    perform_later(name, amount_cents)
  rescue StandardError
    Rails.logger.warn("Umami enqueue failed")
  end

  def perform(name, amount_cents = nil)
    site = self.class.website
    return unless site

    payload = { website: site, hostname: HOST, url: "/commande", name: name, tag: "server" }
    payload[:data] = { amount_eur: amount_cents.fdiv(100) } if amount_cents
    Net::HTTP.start("gateway.umami.is", 443, use_ssl: true, open_timeout: 2, read_timeout: 2, write_timeout: 2) do |http|
      response = http.post("/api/send", { type: "event", payload: payload }.to_json,
        "Content-Type" => "application/json", "User-Agent" => "Mozilla/5.0 (Server)")
      response.value
    end
  rescue StandardError
    # A timeout may follow acceptance. Retrying could count a sale twice.
    Rails.logger.warn("Umami event delivery failed")
  end
end
