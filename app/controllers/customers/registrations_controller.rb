module Customers
  class RegistrationsController < Devise::RegistrationsController
    def create
      super do |user|
        next unless user.persisted? && request.headers["X-SVL-Account-Modal"] == "1"

        # Devise yields before signing a valid registration in.
        sign_up(resource_name, user)
        set_flash_message! :notice, :signed_up
        return render json: { location: after_sign_up_path_for(user) }
      end
    end

    def destroy
      super
    rescue ActiveRecord::InvalidForeignKey
      redirect_to edit_user_registration_path,
        alert: "Pour supprimer un compte associé à des commandes, contactez le service client.", status: :see_other
    end

    protected

    def after_sign_up_path_for(user)
      after_sign_in_path_for(user)
    end
  end
end
