class User < ApplicationRecord
  has_many :orders

  devise :database_authenticatable, :registerable, :rememberable, :validatable, :confirmable, :recoverable

  def verified_checkout_email?(address)
    confirmed? && email == address.to_s.strip.downcase
  end

  def last_paid_delivery
    orders.commercial_sales.where(status: %i[paid sent done]).where.not(paid_at: nil).where.not(commercial_version: nil)
      .order(paid_at: :desc, id: :desc).first&.delivery_snapshot
  end

  protected

  def send_devise_notification(notification, *arguments)
    devise_mailer.public_send(notification, self, *arguments).deliver_later
  end
end
