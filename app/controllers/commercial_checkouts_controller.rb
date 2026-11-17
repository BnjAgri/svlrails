class CommercialCheckoutsController < ApplicationController
  layout "public"
  helper ProductsHelper
  helper_method :stripe_redirect_enabled?, :checkout_open?

  before_action :private_response
  before_action :authorize_commercial_checkout!, except: :status
  before_action :load_cart, only: [ :show, :search, :quote, :confirm ]
  before_action :load_owned_order, only: [ :status, :prepare_payment, :payment, :cancel ]

  rescue_from CommercialCheckoutAccess::Closed, with: :checkout_closed
  rescue_from CheckoutAttempt::Invalid, with: :invalid_attempt
  rescue_from CommercialCheckout::Invalid, Delivery::Preparation::Error,
    CalculateCommercialCheckout::Invalid, with: :invalid_quote
  rescue_from StripeCheckoutRequest::Invalid, StripeOrderLock::Busy,
    CommercialCheckoutCancellation::Uncertain, with: :payment_unavailable
  rescue_from PromotionReservations::Invalid, with: :invalid_promotion
  rescue_from "ActiveJob::EnqueueError", "SolidQueue::Job::EnqueueError", ActiveRecord::RecordInvalid, with: :temporary_failure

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

  def create
    load_submitted_attempt
    # A committed result wins over changed cart, contact fields or expired tokens.
    # The orchestrator rechecks ownership and serializes concurrent submissions.
    attributes = params[:guest].is_a?(ActionController::Parameters) ? params[:guest].permit(*CommercialCheckoutForm::FIELDS) : {}
    @form = CommercialCheckoutForm.new(attributes)
    @selection_token = params[:selection_token].is_a?(String) ? params[:selection_token] : nil
    if @attempt.order_id
      verify_commercial_order!
      return redirect_to_order("Votre commande est déjà enregistrée. Retrouvez son suivi ci-dessous.")
    end
    @cart = SessionCart.new(session)
    @delivery_policy = delivery_preparation.policy
    return render_invalid_form unless @form.valid?

    accepted = session[:commercial_checkout_confirmation]
    unless accepted.is_a?(Hash) && accepted["attempt_token"] == @attempt.token &&
        accepted["quote_digest"].is_a?(String) && accepted["quote_digest"] == params[:quote_digest]
      raise CommercialCheckout::Invalid, "Ce devis a expiré ou a changé. Actualisez le devis avant de le confirmer."
    end
    unless params[:terms_accepted] == "1" && params[:terms_version] == SalesTerms::VERSION
      @quote = CommercialQuote.new(@attempt.commercial_quote_snapshot) if @attempt.commercial_quote_snapshot.is_a?(Hash)
      @confirmed = @quote.present?
      @error = "Veuillez lire et accepter la version actuelle des conditions générales de vente avant de commander."
      return render_invalid_form
    end
    @order = checkout_service.create!(quote_digest: accepted.fetch("quote_digest"),
      request: @form.delivery_request, token: @selection_token, promotion_code: @form.promotion_code,
      terms_version: params[:terms_version])
    # Separate transaction, after order + reservation + notifications have committed.
    # prepare! persists a generation; it never calls Stripe.
    checkout_service.prepare!
    return redirect_to_stripe if stripe_redirect_enabled?

    redirect_to_order("Votre commande est enregistrée. Consultez ci-dessous l’état de votre paiement.")
  end

  def status
    @generation = @order.stripe_checkout_attempts.order(:generation).last
    render :status
  end

  def prepare_payment
    checkout_service.prepare!
    redirect_to_order("La préparation a été reprise. Consultez ci-dessous l’état de votre paiement.")
  end

  def payment
    redirect_to_stripe
  end

  def cancel
    checkout_service.cancel!
    redirect_to_order("Annulation confirmée après vérification de l’absence de paiement.")
  end

  private

  def redirect_to_stripe
    # A second, independent barrier: a UI capability never authorizes emission.
    CommercialCheckoutAccess.public! unless Rails.env.test?
    authorize_stripe_redirect!
    checkout = checkout_service.pay!
    uri = URI.parse(checkout.url.to_s)
    generation = @order.stripe_checkout_attempts.order(:generation).last
    live = generation.configuration_snapshot.fetch("livemode")
    unless checkout.id.to_s.start_with?(live ? "cs_live_" : "cs_test_") && checkout.livemode == live &&
        uri.is_a?(URI::HTTPS) && uri.host == "checkout.stripe.com" && uri.userinfo.nil? && uri.port == 443
      raise StripeCheckoutRequest::Invalid, :session_mismatch
    end
    redirect_to uri.to_s, allow_other_host: true, status: :see_other
  rescue URI::InvalidURIError
    payment_unavailable
  end

  def private_response
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
    # Native POST forms need their same-origin Origin for Rails CSRF validation.
    # Cross-origin navigations still receive no Referer, including the order URL.
    response.headers["Referrer-Policy"] = "same-origin"
  end

  def authorize_commercial_checkout!
    CommercialCheckoutAccess.public!
  end

  def checkout_service
    CommercialCheckout.for_public(session: session, email: @form.email, attempt_token: @attempt&.token)
  end

  def delivery_preparation
    checkout_service.delivery_preparation
  end

  def authorize_stripe_redirect!
    CommercialCheckoutAccess.public!
  end

  def stripe_redirect_enabled?
    checkout_open?
  end

  def checkout_open?
    CommercialCheckoutAccess.open?
  end

  def load_submitted_attempt
    token = params[:attempt_token]
    unless token.is_a?(String) && token.present? && session[:checkout_owner_token].present? && CheckoutAttempt.exists?(token: token)
      raise CheckoutAttempt::Invalid
    end
    @attempt = CheckoutAttempt.for_session(session, submitted_token: token)
    raise CheckoutAttempt::Invalid unless @attempt.token == token
  end

  def load_owned_order
    load_submitted_attempt
    verify_commercial_order!
    @form = CommercialCheckoutForm.new(email: @order.customer_email)
  end

  def verify_commercial_order!
    @order = @attempt.order
    unless @order && @order.user_id.nil? && @order.commercial_version.present? && !@order.stripe_sandbox_run
      raise CheckoutAttempt::Invalid
    end
  end

  def redirect_to_order(message, alert: false)
    redirect_to status_commercial_checkout_path(attempt_token: @attempt.token, anchor: "commercial-order-status"),
      **{ (alert ? :alert : :notice) => message }, status: :see_other
  end

  def payment_unavailable(_error = nil)
    return invalid_quote(_error || CommercialCheckout::Invalid.new("payment_unavailable")) unless @attempt&.reload&.order_id
    redirect_to_order("La préparation ou la vérification du paiement est en attente. Votre commande est conservée. Réessayez depuis ce suivi ; ne créez pas une autre commande.", alert: true)
  end

  def invalid_promotion(error)
    return payment_unavailable(error) if @attempt&.reload&.order_id
    invalid_quote(error)
  end

  def temporary_failure(_error)
    return payment_unavailable if @attempt&.reload&.order_id
    invalid_quote(CommercialCheckout::Invalid.new("temporary_failure"))
  end

  def load_cart
    @cart = SessionCart.new(session)
    if @cart.items.empty? || @cart.items.any? { |item| !item.available? }
      redirect_to cart_path, alert: "Vérifiez votre panier : ajoutez un produit disponible ou retirez les références indisponibles."
      return
    end
    @delivery_policy = CommercialPolicy.load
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
    session.delete(:commercial_checkout_confirmation)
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
