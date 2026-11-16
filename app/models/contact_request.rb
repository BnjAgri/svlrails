class ContactRequest
  include ActiveModel::Model
  include ActiveModel::Attributes

  attribute :name, :string
  attribute :email, :string
  attribute :message, :string
  attribute :order_reference, :string

  validates :name, :email, :message, presence: true
  validates :name, length: { maximum: 200 }
  validates :email, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :message, length: { maximum: 10000 }
  validates :order_reference, length: { maximum: 120 }
end
