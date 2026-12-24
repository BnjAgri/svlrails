class CustomerMailer < Devise::Mailer
  include BuyerMailBranding

  self.delivery_job = OrderMailDeliveryJob
  self.deliver_later_queue_name = :mailers

  default from: -> { Rails.application.config.x.order_email.from.presence || ("recette@example.test" if Rails.env.local?) },
    reply_to: -> { Rails.application.config.x.order_email.from.presence }

  def confirmation_instructions(record, token, opts = {})
    buyer_notification(record, token, :confirmation_instructions, "Confirmez votre adresse email", opts)
  end

  def reset_password_instructions(record, token, opts = {})
    buyer_notification(record, token, :reset_password_instructions, "Réinitialisez votre mot de passe", opts)
  end

  private

  def buyer_notification(record, token, action, title, opts)
    @title = title
    @token = token
    attach_buyer_logo
    devise_mail(record, action, { subject: title, template_path: "customer_mailer" }.merge(opts)) do |format|
      format.text
      format.html { render layout: "buyer_mailer" }
    end
  end
end
