# 21O-A has no activation switch. Configuration, ENV and HTTP cannot open it.
class CommercialCheckoutAccess
  class Closed < StandardError; end

  def self.public!
    raise Closed, "Le checkout commercial est fermé (21O-A)."
  end

  def self.test_only!
    public! unless Rails.env.test?
  end

  def self.historical!(order)
    public! if order.commercial_version.present?
  end
end
