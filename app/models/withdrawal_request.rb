class WithdrawalRequest < ApplicationRecord
  attr_readonly :submission_key, :name, :email, :purchase_details, :submitted_at

  validates :submission_key, :name, :email, :purchase_details, :submitted_at, presence: true
  validates :submission_key, format: { with: /\A[0-9a-f-]{36}\z/ }
  validates :name, length: { maximum: 200 }
  validates :email, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :purchase_details, length: { maximum: 10000 }

  def notify!
    with_lock do
      return if notified_at?

      OrderMailer.withdrawal_received(self).deliver_later
      OrderMailer.withdrawal_requested(self).deliver_later
      update!(notified_at: Time.current)
    end
  end
end
