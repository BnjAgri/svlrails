# The public 21O-A guard stays closed. Only a server sandbox capability is admitted.
class CommercialCheckoutAccess
  class Closed < StandardError; end

  def self.public!
    raise Closed, "Le checkout commercial est fermé (21O-A)."
  end

  def self.test_only!
    public! unless Rails.env.test?
  end

  def self.rehearsal!(sandbox: nil, order: nil)
    return test_only! unless sandbox
    public! unless sandbox.instance_of?(StripeSandboxAccess)
    sandbox.verify!(order: order)
  end

  def self.historical!(order)
    public! if order.commercial_version.present?
  end
end
