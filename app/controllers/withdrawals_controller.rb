class WithdrawalsController < ApplicationController
  layout "public"
  before_action :private_response
  rate_limit to: 10, within: 1.minute, only: [ :review, :create ],
    with: -> { render plain: "Veuillez patienter avant de réessayer.", status: :too_many_requests }

  def new
    @withdrawal = WithdrawalRequest.new
  end

  def review
    attributes = params.require(:withdrawal_request).permit(:name, :email, :purchase_details)
    @withdrawal = WithdrawalRequest.new(attributes.merge(submission_key: SecureRandom.uuid, submitted_at: Time.current))
    return render :new, status: :unprocessable_content unless @withdrawal.valid?

    @declaration_token = verifier.generate(@withdrawal.attributes.slice("name", "email", "purchase_details", "submission_key"),
      purpose: :withdrawal, expires_in: 2.hours)
    render :review
  end

  def create
    attributes = verifier.verified(params[:declaration_token].to_s, purpose: :withdrawal)
    unless attributes.is_a?(Hash)
      @withdrawal = WithdrawalRequest.new
      @delivery_error = "Cette confirmation a expiré. Saisissez à nouveau votre déclaration."
      return render :new, status: :unprocessable_content
    end
    @declaration_token = params[:declaration_token]
    @withdrawal = WithdrawalRequest.create_or_find_by!(submission_key: attributes.fetch("submission_key")) do |record|
      record.assign_attributes(attributes.except("submission_key").merge("submitted_at" => Time.current))
    end
    @withdrawal.notify!
    render :received
  rescue ActiveJob::EnqueueError, SolidQueue::Job::EnqueueError
    @delivery_error = "Votre déclaration est enregistrée. L’envoi des e-mails est en attente ; vous pouvez réessayer la confirmation sans créer de doublon."
    render :review, status: :service_unavailable
  end

  private

  def verifier
    Rails.application.message_verifier(:withdrawal_declaration)
  end

  def private_response
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
  end
end
