require "application_system_test_case"
require "minitest/mock"

class CustomerConfirmationsSystemTest < ApplicationSystemTestCase
  setup do
    @previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
  end

  teardown { ActionController::Base.allow_forgery_protection = @previous_csrf }

  test "an emailed link waits for confirmation from the French form" do
    user = User.create!(email: "browser-confirmation@example.test", password: "password123")
    visit user_confirmation_url(confirmation_token: user.confirmation_token)
    assert_selector "main h1", text: "Confirmer mon adresse e-mail"
    assert_not user.reload.confirmed?
    click_button "Confirmer mon adresse e-mail"
    assert_current_path new_user_session_path, ignore_query: true
    assert user.reload.confirmed?
  end

  test "the account modal displays the French message when the login limit is reached" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      connection = ActionDispatch::Integration::Session.new(Rails.application)
      ActionController::Base.allow_forgery_protection = false
      20.times do
        connection.post user_session_path, params: { user: { email: users(:customer).email, password: "wrong-test-password" } }
        assert_equal 422, connection.response.status
      end
      ActionController::Base.allow_forgery_protection = true

      visit root_url
      find("[data-account-open=orders]", match: :first).click
      within("#customer-account.show form[data-client-auth-form]") do
        fill_in "Adresse e-mail", with: users(:customer).email
        fill_in "Mot de passe", with: "password123"
        click_button "Se connecter"
      end
      assert_selector "#customer-account [data-client-auth-target=error]", text: "Trop de demandes. Veuillez patienter avant de réessayer."
    end
  end
end
