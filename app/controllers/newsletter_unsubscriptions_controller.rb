class NewsletterUnsubscriptionsController < ApplicationController
  layout "public"
  before_action :private_customer_response, :load_token

  def show
    @subscription = NewsletterSubscription.find_by_token_for(:unsubscribe, @token)
    render :show, status: (@subscription ? :ok : :not_found)
  end

  def create
    return render :show, status: :not_found unless NewsletterSubscription.withdraw_from_token(@token)

    redirect_to newsletter_unsubscribe_path(token: @token), status: :see_other
  end

  private

  def load_token
    response.headers["Referrer-Policy"] = "no-referrer"
    @token = params[:token]
    return if @token.is_a?(String) && @token.present? && @token.bytesize <= 512

    render :show, status: :not_found
  end
end
