require "test_helper"

class CustomerConfirmationsTest < ActionDispatch::IntegrationTest
  setup do
    @previous_csrf = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    @user = User.create!(email: "confirmation@example.test", password: "password123")
  end

  teardown { ActionController::Base.allow_forgery_protection = @previous_csrf }

  test "an existing email link opens a private page until the CSRF-protected confirmation" do
    token = @user.confirmation_token
    get user_confirmation_path, params: { confirmation_token: token }
    assert_response :success
    assert_equal "private, no-store", response.headers["Cache-Control"]
    assert_equal "strict-origin", response.headers["Referrer-Policy"]
    assert_select "main h1", "Confirmer mon adresse e-mail"
    csrf_token = form_token
    assert_not @user.reload.confirmed?

    head user_confirmation_path, params: { confirmation_token: token }
    assert_response :success
    assert_not @user.reload.confirmed?

    post confirm_user_confirmation_path, params: { confirmation_token: token }
    assert_response :unprocessable_content
    assert_not @user.reload.confirmed?

    post confirm_user_confirmation_path, params: { confirmation_token: token, authenticity_token: csrf_token },
      headers: { "HTTP_ORIGIN" => request.base_url }
    assert_response :see_other
    assert_redirected_to new_user_session_path(account_destination: "orders")
    assert @user.reload.confirmed?
  end

  test "an email change is only applied by explicit confirmation" do
    @user.confirm
    old_email = @user.email
    @user.update!(email: "reconfirmation@example.test")
    token = @user.confirmation_token

    get user_confirmation_path(confirmation_token: token)
    assert_response :success
    assert_equal old_email, @user.reload.email
    post confirm_user_confirmation_path, params: { confirmation_token: token, authenticity_token: form_token }
    assert_response :see_other
    assert_equal "reconfirmation@example.test", @user.reload.email
    assert_nil @user.unconfirmed_email
  end

  test "Devise rejects an expired token even after an explicit valid form submission" do
    @user.update!(confirmation_sent_at: 4.days.ago)
    token = @user.confirmation_token
    get user_confirmation_path(confirmation_token: token)
    assert_response :success
    post confirm_user_confirmation_path, params: { confirmation_token: token, authenticity_token: form_token }
    assert_response :unprocessable_content
    assert_select "main [role=alert]", text: /a expiré/
    assert_not @user.reload.confirmed?
  end

  private

  def form_token
    css_select("form[action='#{confirm_user_confirmation_path}'] input[name=authenticity_token]").sole["value"]
  end
end
