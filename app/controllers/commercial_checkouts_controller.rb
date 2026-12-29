class CommercialCheckoutsController < ApplicationController
  layout "public"
  helper ProductsHelper
  helper_method :stripe_redirect_enabled?, :checkout_open?, :verified_customer

  before_action :private_customer_response
  before_action :authorize_commercial_checkout!, except: [ :status, :subscribe_newsletter ]
  before_action :load_cart, only: [ :show, :search, :quote, :draft ]
  limit_public_requests to: 45, within: 1.minute, only: [ :search, :quote, :create ]
  before_action :load_owned_order, only: [ :status, :subscribe_newsletter, :prepare_payment, :payment, :cancel ]

  rescue_from CommercialCheckoutAccess::Closed, with: :checkout_closed
  rescue_from CheckoutAttempt::Invalid, with: :invalid_attempt
  rescue_from CommercialCheckout::Invalid, Delivery::Preparation::Error,
    CalculateCommercialCheckout::Invalid, with: :invalid_quote
  rescue_from StripeCheckoutRequest::Invalid, StripeOrderLock::Busy,
    CommercialCheckoutCancellation::Uncertain, with: :payment_unavailable
  rescue_from PromotionReservations::Invalid, with: :invalid_promotion
  rescue_from "ActiveJob::EnqueueError", "SolidQueue::Job::EnqueueError", ActiveRecord::RecordInvalid, with: :temporary_failure

  def show
    attempt = CheckoutAttempt.existing_for_session(session) if user_signed_in?
    draft = attempt&.active_customer_draft || {}
    @form = CommercialCheckoutForm.new(draft.fetch("fields", {}))
    @form.complete_from_profile(verified_customer) if verified_customer
    @delivery_chosen = draft["delivery_chosen"]
    if @delivery_chosen
      @resumed_pickup = saved_pickup(draft)
      @selection_token = draft["selection_token"] if @form.mode == "relay" && !@resumed_pickup
    elsif verified_customer
      propose_last_delivery
    end
    @verify_home = @form.mode == "home" && !@quote
    render :show
  end

  def draft
    @form = CommercialCheckoutForm.new(params.require(:guest).permit(*CommercialCheckoutForm::FIELDS))
    @attempt = CheckoutAttempt.for_session(session)
    token = params[:selection_token].presence if params[:selection_token].is_a?(String) && params[:selection_token].bytesize <= 8192
    chosen = params[:delivery_chosen] == "1" || token.present? || @form.mode == "home"
    @attempt.save_customer_draft!(fields: @form.draft_fields, delivery_chosen: chosen,
      selection_token: token, quote_digest: params[:quote_digest])
    store_location_for(:user, commercial_checkout_path)
    if request.headers["X-SVL-Account-Modal"] == "1"
      head :no_content
    else
      redirect_to new_user_session_path, status: :see_other
    end
  end

  def search
    prepare_submission
    @selection_token = nil
    return render_invalid_form unless @form.valid?

    if @form.mode == "relay"
      @error = "Activez JavaScript pour ouvrir le sélecteur de points de retrait."
      return render_invalid_form
    end

    listing = delivery_preparation.search(@form.delivery_request, owner: CheckoutAttempt.session_digest(session))
    @selection_token = listing.fetch("choices").sole.fetch("selection_token")
    calculate_quote
    @focus_target = "checkout-summary-heading"
    render :show
  end

  def quote
    prepare_submission
    if params[:quote_action] == "resume_pickup"
      @resumed_pickup = saved_pickup(@attempt.active_customer_draft) if user_signed_in?
      raise CheckoutAttempt::Invalid unless @resumed_pickup
    end
    return render_invalid_form unless @form.valid?

    case params[:quote_action]
    when "check_previous_pickup"
      return check_previous_pickup
    when "confirm_previous_pickup"
      raise CheckoutAttempt::Invalid unless verified_customer

      @selection_token = params[:pickup_candidate_token]
      calculate_quote
    when "resume_pickup"
      reference = @resumed_pickup.fetch("relay_reference")
      @resumed_pickup = nil
      quote_pickup(reference)
    else
      quote_delivery
    end
    @focus_target = params[:quote_action] == "apply" ? "checkout-promotion-result" : "checkout-summary-heading"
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
    @delivery_chosen = true
    @save_address = params[:save_profile_address] == "1"
    @delivery_policy = delivery_preparation.policy
    return render_invalid_form unless @form.valid?

    unless params[:terms_accepted] == "1" && params[:terms_version] == SalesTerms::VERSION
      calculate_quote
      @error = "Veuillez lire et accepter la version actuelle des conditions générales de vente avant de commander."
      return render_invalid_form
    end
    @order = checkout_service.create!(quote_digest: params[:quote_digest],
      request: @form.delivery_request, token: @selection_token, promotion_code: @form.promotion_code,
      terms_version: params[:terms_version], customer: verified_customer, save_address: @save_address)
    # Separate transaction, after the order and any reservation have committed.
    # prepare! persists a generation; it never calls Stripe.
    checkout_service.prepare!
    return redirect_to_stripe if stripe_redirect_enabled?

    redirect_to_order("Votre commande est enregistrée. Consultez ci-dessous l’état de votre paiement.")
  rescue CommercialCheckout::QuoteChanged
    refresh_submitted_quote
  end

  def status
    @generation = @order.stripe_checkout_attempts.order(:generation).last
    render :status
  end

  def subscribe_newsletter
    @order.with_lock do
      verify_commercial_order!
      raise CheckoutAttempt::Invalid unless @order.claimable_payment?

      if params[:newsletter_consent] == "1"
        NewsletterSubscription.subscribe_from_order!(@order.customer_email)
        flash[:notice] = "Votre inscription à la newsletter est confirmée."
      else
        flash[:alert] = "Cochez la case pour confirmer votre inscription à la newsletter."
      end
    end
    redirect_to status_commercial_checkout_path(attempt_token: @attempt.token, anchor: "newsletter"), status: :see_other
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
    UmamiJob.record("begin_payment", generation.total_cents) if live && request.host == UmamiJob::HOST
  rescue URI::InvalidURIError
    payment_unavailable
  end

  def verified_customer
    current_user if current_user&.confirmed?
  end

  def propose_last_delivery
    delivery = verified_customer.last_paid_delivery
    case delivery&.fetch("mode", nil)
    when "home"
      @form.mode = "home"
      @previous_home = true
    when "relay"
      @previous_pickup = delivery["relay_reference"].present?
    end
  end

  def check_previous_pickup
    reference = verified_customer&.last_paid_delivery&.fetch("relay_reference", nil)
    raise CheckoutAttempt::Invalid unless reference && @form.mode == "relay"

    selection, token = delivery_preparation.select_pickup(@form.delivery_request,
      reference: reference, owner: CheckoutAttempt.session_digest(session))
    @pickup_candidate = selection.fetch("service")
    @pickup_candidate_token = token
    @focus_target = "checkout-previous-pickup"
    render :show
  rescue Delivery::Preparation::Error => error
    if %i[service_unavailable not_found destination_not_allowed stale_selection].include?(error.code)
      @previous_pickup = false
      @error = "Votre ancien point de retrait n’est plus disponible pour cette commande. Choisissez un autre Point Relais ou Locker."
      render_invalid_form
    else
      invalid_quote(error)
    end
  end

  def saved_pickup(draft)
    draft if @form.mode == "relay" && draft["selection_token"].present? && draft["relay_reference"].present?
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
    unless @order && (@order.user_id.nil? || @order.user_id == current_user&.id) && @order.commercial_version.present? && !@order.stripe_sandbox_run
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
    @delivery_chosen = true
    @save_address = params[:save_profile_address] == "1"
    @form = CommercialCheckoutForm.new(params.require(:guest).permit(*CommercialCheckoutForm::FIELDS))
    @selection_token = params[:selection_token].is_a?(String) ? params[:selection_token].presence : nil
    @previous_pickup = true if params[:quote_action] == "check_previous_pickup" && verified_customer
    @attempt = CheckoutAttempt.for_session(session)
    @attempt.with_lock do
      @attempt.verify_session!(CheckoutAttempt.session_digest(session))
      raise CommercialCheckout::Invalid, "Cette tentative possède déjà une commande." if @attempt.order_id
      @attempt.update!(commercial_quote_snapshot: nil, commercial_quoted_at: nil)
    end
  end

  def quote_delivery
    if params.key?(:pickup_reference)
      quote_pickup(params[:pickup_reference])
    else
      calculate_quote
    end
  end

  def quote_pickup(reference)
    @selection_token = nil
    @quote, @selection_token = checkout_service.quote_for_pickup!(request: @form.delivery_request,
      reference: reference, promotion_code: @form.promotion_code)
  end

  def calculate_quote
    @quote = checkout_service.quote!(request: @form.delivery_request, token: @selection_token, promotion_code: @form.promotion_code)
  end

  def refresh_submitted_quote
    calculate_quote
    @error = "Le récapitulatif a changé ou a expiré. Vérifiez le total et acceptez à nouveau les CGV avant de commander."
    render_invalid_form
  rescue CommercialCheckout::Invalid, Delivery::Preparation::Error, CalculateCommercialCheckout::Invalid => error
    invalid_quote(error)
  end

  def render_invalid_form
    @focus_target = "checkout-errors"
    render :show, status: :unprocessable_content
  end

  def invalid_quote(error)
    if error.is_a?(Delivery::Preparation::Error)
      Rails.logger.info { "checkout_delivery_rejected code=#{error.code}" }
    end
    @error = helpers.checkout_error_message(error)
    @form ||= CommercialCheckoutForm.new
    if @form.mode == "home" && error.is_a?(Delivery::Preparation::Error)
      case error.code
      when :service_unavailable
        @error = "La livraison à domicile n’est pas disponible pour cette commande. Choisissez un Point Relais ou un Locker."
      when :invalid_address, :invalid_recipient, :destination_not_allowed, :stale_selection, :shipping_option_rejected
        @retry_home = %i[stale_selection shipping_option_rejected].include?(error.code)
      else
        @retry_home = true
        @error = "La vérification de la livraison à domicile a échoué. Réessayez."
      end
    end
    @focus_target = "checkout-errors"
    @phone_required = error.is_a?(Delivery::Preparation::Error) && error.code == :invalid_recipient
    @selection_token = nil if error.is_a?(Delivery::Preparation::Error)
    render :show, status: :unprocessable_content
  end

  def invalid_attempt
    head :not_found
  end

  def checkout_closed
    render :closed, status: :forbidden
  end
end
