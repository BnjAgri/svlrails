# One purchase intent per order, retained even after an ambiguous provider error.
class SendcloudShipment < ApplicationRecord
  belongs_to :order
  attr_readonly :order_id, :external_reference, :request_payload
  validates :external_reference, presence: true, uniqueness: true
  validates :status, inclusion: { in: %w[uncertain ready] }

  def ready?
    status == "ready"
  end
end
