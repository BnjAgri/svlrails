module Admin
  class BaseController < ApplicationController
    before_action :private_customer_response
    before_action :authenticate_user!
    before_action :require_admin

    private

    def require_admin
      head :forbidden unless current_user.admin? && current_user.confirmed?
    end
  end
end
