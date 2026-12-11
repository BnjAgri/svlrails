module Customers
  class SessionsController < Devise::SessionsController
    limit_public_requests to: 20, within: 5.minutes, only: :create

    def create
      super do |user|
        return render json: { location: after_sign_in_path_for(user) } if request.headers["X-SVL-Account-Modal"] == "1"
      end
    end
  end
end
