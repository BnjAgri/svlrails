class Order < ApplicationRecord
  PAID_STATUSES = %w[paid sent done].freeze

  belongs_to :user, optional: true
  has_one :stripe_sandbox_run, dependent: :restrict_with_exception
  scope :commercial_sales, -> { where.not(id: StripeSandboxRun.where.not(order_id: nil).select(:order_id)) }
  scope :verified_sales, -> { commercial_sales.where(status: PAID_STATUSES).where.not(paid_at: nil) }
  has_many :order_items, dependent: :destroy
  has_many :products, through: :order_items
  has_many :stripe_payment_incidents, dependent: :restrict_with_exception
  has_many :shipping_holds, class_name: "OrderShippingHold", dependent: :restrict_with_exception
  has_one :checkout_attempt, dependent: :restrict_with_exception
  has_one :promotion_reservation, dependent: :restrict_with_exception
  has_many :stripe_checkout_attempts, dependent: :restrict_with_exception

  attr_readonly :commercial_version, :currency, :pricing_policy_version, :quote_digest,
    :fiscal_snapshot, :promotion_snapshot, :delivery_snapshot, :tax_breakdown,
    :terms_version, :terms_accepted_at, :terms_text, :delivery_commitment

  validates :terms_accepted_at, :terms_text, :delivery_commitment, presence: true, if: -> { terms_version.present? }

  def payment_recorded?
    paid_at.present? && PAID_STATUSES.include?(status)
  end

  def claimable_payment?
    payment_recorded? && !stripe_sandbox_run && !payment_review_required?
  end

  def shipping_blocked?
    shipping_holds.active.exists?
  end

  def payment_review_required?
    stripe_payment_incidents.unresolved.exists?
  end

  enum :status, { pending: 0, paid: 1, sent: 2, done: 3, cancelled: 4 }

  validates :customer_email, :shipping_first_name, :shipping_last_name,
    :shipping_address, :shipping_postcode, :shipping_city, presence: true
  validates :subtotal_cents, :discount_cents, :shipping_cents, :total_cents,
    numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  with_options if: -> { !commercial_version.nil? } do
    validates :commercial_version, :pricing_policy_version, presence: true
    validates :currency, inclusion: { in: [ "EUR" ] }
    validates :quote_digest, format: { with: /\A[a-f0-9]{64}\z/ }
    validate :validate_commercial_snapshot
  end
  validate :preserve_commercial_amounts, on: :update

  private

  def validate_commercial_snapshot
    amounts = [ subtotal_cents, discount_cents, shipping_cents, total_cents ]
    unless amounts.all? { |value| value.is_a?(Integer) && value.between?(0, CommercialMoney::MAX_CENTS) } &&
        discount_cents <= subtotal_cents && total_cents == subtotal_cents - discount_cents + shipping_cents
      errors.add(:base, "Montants commerciaux incohérents.")
    end
    unless fiscal_snapshot.is_a?(Hash) && fiscal_snapshot.present? && delivery_snapshot.is_a?(Hash) &&
        delivery_snapshot["net_cents"] == shipping_cents && delivery_snapshot["policy_version"] == pricing_policy_version &&
        (promotion_snapshot.nil? || promotion_snapshot.is_a?(Hash))
      errors.add(:base, "Snapshots commerciaux incomplets.")
    end
    valid_breakdown = tax_breakdown.is_a?(Array) && tax_breakdown.any? && tax_breakdown.all? do |group|
      group.is_a?(Hash) && %w[net_cents total_excl_tax_cents tax_cents].all? { |key| group[key].is_a?(Integer) && group[key] >= 0 } &&
        group["net_cents"] == group["total_excl_tax_cents"] + group["tax_cents"]
    end
    unless valid_breakdown && tax_breakdown.sum { |group| group["net_cents"] } == total_cents
      errors.add(:tax_breakdown, "doit conserver les totaux TTC, HT et TVA")
    end
  end

  def preserve_commercial_amounts
    if commercial_version_in_database.present? && %w[subtotal_cents discount_cents shipping_cents total_cents].any? { |key| will_save_change_to_attribute?(key) }
      errors.add(:base, "Les montants commerciaux historisés ne sont pas modifiables.")
    end
  end
end
