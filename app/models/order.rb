class Order < ApplicationRecord
  belongs_to :user, optional: true
  has_many :order_items, dependent: :destroy
  has_many :products, through: :order_items
  has_many :stripe_payment_incidents, dependent: :restrict_with_exception
  has_one :checkout_attempt, dependent: :restrict_with_exception

  def payment_review_required?
    stripe_payment_incidents.unresolved.exists?
  end

  enum :status, { pending: 0, paid: 1, sent: 2, done: 3, cancelled: 4 }

  validates :customer_email, :shipping_first_name, :shipping_last_name,
    :shipping_address, :shipping_postcode, :shipping_city, presence: true
  validates :subtotal_cents, :discount_cents, :shipping_cents, :total_cents,
    numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
