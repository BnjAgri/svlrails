class OrderShippingHold < ApplicationRecord
  belongs_to :order
  belongs_to :blocked_by, class_name: "User"
  belongs_to :released_by, class_name: "User", optional: true

  attr_readonly :order_id, :blocked_by_id, :created_at

  scope :active, -> { where(released_at: nil) }

  def active?
    released_at.nil?
  end
end
