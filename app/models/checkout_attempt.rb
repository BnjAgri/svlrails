class CheckoutAttempt < ApplicationRecord
  class Invalid < StandardError; end

  belongs_to :order, optional: true
  validates :token, :session_digest, presence: true
  # The unique SQL index coordinates create_or_find_by! across connections.

  # The encrypted session's cart generation is authoritative. An arbitrary new
  # form/header key cannot create a second attempt for that same cart.
  def self.for_session(session, submitted_token: nil)
    digest = session_digest(session)
    if submitted_token.present?
      raise Invalid, "Invalid checkout attempt." unless submitted_token.is_a?(String)
      requested = find_by(token: submitted_token)
      if requested
        requested.verify_session!(digest)
        return requested if requested.order_id.present?
        unless requested.token == session[:checkout_cart_token]
          raise Invalid, "This checkout form no longer matches the cart."
        end
      end
    end

    if session[:cart].blank? && session[:checkout_cart_token].blank?
      raise Invalid, "Your cart is empty."
    end
    # Deterministic fallback for carts already present before this deployment:
    # concurrent requests with the same old cookie still resolve the same row.
    token = session[:checkout_cart_token] ||= Digest::SHA256.hexdigest("checkout-cart:#{digest}")
    attempt = create_or_find_by!(token: token) { |record| record.session_digest = digest }
    attempt.verify_session!(digest)
    attempt
  end

  def self.session_digest(session)
    # Keep browser ownership across a normal authentication ID renewal, while
    # retaining no raw session identifier in PostgreSQL. A reset drops this token.
    session[:cart]
    owner = session[:checkout_owner_token] ||= session.id.private_id
    Digest::SHA256.hexdigest(owner)
  end

  def self.existing_for_session(session)
    token = session[:checkout_cart_token]
    owner = session[:checkout_owner_token]
    return if token.blank? || owner.blank?

    find_by(token: token, session_digest: Digest::SHA256.hexdigest(owner))
  end

  def save_customer_draft!(fields:, delivery_chosen:, selection_token:, quote_digest:)
    # Expired snapshots aren't used even if a browser never comes back.
    self.class.where(customer_draft_expires_at: ...Time.current)
      .update_all(customer_draft: nil, customer_draft_expires_at: nil)
    with_lock do
      raise Invalid if order_id.present?

      snapshot = CommercialQuote.new(commercial_quote_snapshot) if commercial_quote_snapshot.present?
      pickup = snapshot.data["delivery"] if selection_token && snapshot && snapshot.quote_digest == quote_digest
      update!(customer_draft: {
        "fields" => fields, "delivery_chosen" => delivery_chosen,
        "selection_token" => selection_token, "relay_reference" => pickup&.fetch("relay_reference", nil),
        "relay_name" => pickup&.dig("selection", "service", "name")
      }, customer_draft_expires_at: 30.minutes.from_now)
    end
  end

  def active_customer_draft
    return {} unless customer_draft_expires_at&.future? && order_id.nil?

    customer_draft || {}
  end

  def verify_session!(digest)
    unless digest.is_a?(String) && ActiveSupport::SecurityUtils.secure_compare(session_digest, digest)
      raise Invalid, "Invalid checkout attempt."
    end
  end
end
