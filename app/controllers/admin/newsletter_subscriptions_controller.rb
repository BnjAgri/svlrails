require "csv"

module Admin
  class NewsletterSubscriptionsController < BaseController
    before_action :private_customer_response

    def index
      @subscriptions = NewsletterSubscription.active.order(:email)
    end

    def export
      csv = CSV.generate("\uFEFF", col_sep: ";", row_sep: "\r\n") do |file|
        file << %w[email date_accord source_accord url_desinscription]
        NewsletterSubscription.active.find_each do |subscription|
          file << [ spreadsheet_email(subscription.email), subscription.consented_at.utc.iso8601,
            subscription.consent_source, newsletter_unsubscribe_url(token: subscription.generate_token_for(:unsubscribe)) ]
        end
      end
      send_data csv, filename: "abonnements-newsletter.csv", type: "text/csv; charset=utf-8"
    end

    private

    def spreadsheet_email(email)
      # Some spreadsheet applications interpret these leading characters as formulas.
      email.start_with?("=", "+", "-", "@") ? "'#{email}" : email
    end
  end
end
