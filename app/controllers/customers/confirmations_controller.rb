module Customers
  class ConfirmationsController < Devise::ConfirmationsController
    protected

    def after_confirmation_path_for(_name, user)
      current_user == user ? after_sign_in_path_for(user, fallback: order_history_path) : new_user_session_path(account_destination: "orders")
    end

    def after_resending_confirmation_instructions_path_for(_name)
      user_signed_in? ? order_history_path : new_user_session_path(account_destination: "orders")
    end
  end
end
