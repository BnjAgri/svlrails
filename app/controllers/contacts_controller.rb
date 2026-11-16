class ContactsController < ApplicationController
  layout "public"
  before_action :private_response
  rate_limit to: 5, within: 1.minute, only: :create,
    with: -> { render plain: "Veuillez patienter avant de réessayer.", status: :too_many_requests }

  def new
    @contact = ContactRequest.new
  end

  def create
    @contact = ContactRequest.new(params.require(:contact_request).permit(:name, :email, :message, :order_reference))
    return render :new, status: :unprocessable_content unless @contact.valid?

    OrderMailer.contact_requested(@contact.attributes).deliver_later
    redirect_to contact_path, notice: "Votre message a été transmis. Nous vous répondrons par e-mail."
  rescue ActiveJob::EnqueueError, SolidQueue::Job::EnqueueError
    @delivery_error = "Votre message n’a pas pu être transmis. Réessayez ou écrivez à spirulineventoux@gmail.com."
    render :new, status: :service_unavailable
  end

  private

  def private_response
    response.headers["Cache-Control"] = "private, no-store"
    response.headers["X-Robots-Tag"] = "noindex, nofollow"
  end
end
