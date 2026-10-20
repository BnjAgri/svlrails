class CommercialCheckoutsController < ApplicationController
  layout "public"
  helper ProductsHelper

  before_action :private_response
  before_action :authorize_commercial_checkout!
  before_action :load_cart

  rescue_from CommercialCheckoutAccess::Closed, with: :checkout_closed
  rescue_from CheckoutAttempt::Invalid, with: :invalid_attempt
  rescue_from CommercialCheckout::Invalid, Delivery::Preparation::Error,
    CalculateCommercialCheckout::Invalid, with: :invalid_quote

  def show
    @form = CommercialCheckoutForm.new
    render :show
  end

  def search
    prepare_submission
    @selection_token = nil
    return render_invalid_form unless @form.valid?

    @listing = delivery_preparation.search(@form.delivery_request, owner: CheckoutAttempt.session_digest(session))
    @focus_target = "checkout-results-heading"
    render :show
  end

  def quote
    prepare_submission
    return render_invalid_form unless @form.valid?

    @quote = checkout_service.quote!(request: @form.delivery_request, token: @selection_token, promotion_code: @form.promotion_code)
    @focus_target = params[:quote_action] == "apply" ? "checkout-promotion-result" : "checkout-summary-heading"
    render :show
  end

  def confirm
    prepare_submission
    return render_invalid_form unless @form.valid?

    unless @previous_quote && @previous_quoted_at&.between?(CommercialCheckout::QUOTE_LIFETIME.ago, Time.current) &&
        CommercialQuote.new(@previous_quote).quote_digest == params[:quote_digest]
      raise CommercialCheckout::Invalid, "Ce devis a expiré ou a changé. Actualisez le devis avant de le confirmer."
    end
    @quote = checkout_service.quote!(request: @form.delivery_request, token: @selection_token, promotion_code: @form.promotion_code)
    if @quote.quote_digest != params[:quote_digest]
      @error = "Les conditions ont changé. Vérifiez le nouveau total et confirmez à nouveau le devis."
      @focus_target = "checkout-errors"
      return render :show, status: :unprocessable_content
    end

    session[:commercial_checkout_confirmation] = { "attempt_token" => @attempt.token, "quote_digest" => @quote.quote_digest }
    @confirmed = true
    @focus_target = "checkout-confirmation"
    render :show
  end

  private

  def private_response
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
  end

  def authorize_commercial_checkout!
    CommercialCheckoutAccess.public!
  end

  # No application factory or configuration can enable the preparatory interface.
  # Tests override these methods locally with explicit synthetic dependencies.
  def checkout_service
    CommercialCheckoutAccess.public!
  end

  def delivery_preparation
    CommercialCheckoutAccess.public!
  end

  def load_cart
    @cart = SessionCart.new(session)
    if @cart.items.empty? || @cart.items.any? { |item| !item.available? }
      redirect_to cart_path, alert: "Vérifiez votre panier : ajoutez un produit disponible ou retirez les références indisponibles."
      return
    end
    @delivery_policy = delivery_preparation.policy
  end

  def prepare_submission
    @form = CommercialCheckoutForm.new(params.require(:guest).permit(*CommercialCheckoutForm::FIELDS))
    @selection_token = params[:selection_token].is_a?(String) ? params[:selection_token].presence : nil
    session.delete(:commercial_checkout_confirmation)
    @attempt = CheckoutAttempt.for_session(session)
    @attempt.with_lock do
      @attempt.verify_session!(CheckoutAttempt.session_digest(session))
      raise CommercialCheckout::Invalid, "Cette tentative possède déjà une commande." if @attempt.order_id
      @previous_quote = @attempt.commercial_quote_snapshot
      @previous_quoted_at = @attempt.commercial_quoted_at
      @attempt.update!(commercial_quote_snapshot: nil, commercial_quoted_at: nil)
    end
  end

  def render_invalid_form
    @focus_target = "checkout-errors"
    render :show, status: :unprocessable_content
  end

  def invalid_quote(error)
    @error = helpers.checkout_error_message(error)
    @focus_target = "checkout-errors"
    @phone_required = error.is_a?(Delivery::Preparation::Error) && error.code == :invalid_recipient
    @selection_token = nil if error.is_a?(Delivery::Preparation::Error)
    @form ||= CommercialCheckoutForm.new
    render :show, status: :unprocessable_content
  end

  def invalid_attempt
    head :not_found
  end

  def checkout_closed
    render :closed, status: :forbidden
  end
end
