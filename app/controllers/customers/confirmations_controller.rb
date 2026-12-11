module Customers
  class ConfirmationsController < Devise::ConfirmationsController
    before_action :confirmation_referrer_policy, only: [ :show, :confirm ]
    limit_public_requests to: 10, within: 15.minutes, name: :ip, only: :create
    limit_public_requests to: 3, within: 15.minutes, by: :rate_limit_email, name: :email, only: :create

    def show
      @confirmation_token = confirmation_token
    end

    def confirm
      self.resource = resource_class.confirm_by_token(confirmation_token)
      if resource.errors.empty?
        set_flash_message!(:notice, :confirmed)
        redirect_to after_confirmation_path_for(resource_name, resource), status: :see_other
      else
        @confirmation_failed = true
        render :show, status: :unprocessable_content
      end
    end

    protected

    def after_confirmation_path_for(_name, user)
      current_user == user ? after_sign_in_path_for(user, fallback: order_history_path) : new_user_session_path(account_destination: "orders")
    end

    def after_resending_confirmation_instructions_path_for(_name)
      user_signed_in? ? order_history_path : new_user_session_path(account_destination: "orders")
    end

    private

    def confirmation_token
      token = params[:confirmation_token]
      token if token.is_a?(String) && token.present? && token.bytesize <= 512
    end

    def confirmation_referrer_policy
      response.headers["Referrer-Policy"] = "strict-origin"
    end
  end
end
