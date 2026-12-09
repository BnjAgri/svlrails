require "test_helper"

class CustomerOrderHistoryTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  test "a guest can claim just the paid order in the link after confirming the matching account" do
    order = orders(:guest)
    order.update!(status: :paid, paid_at: Time.current)
    another_order = order.dup
    another_order.save!
    token = order.signed_id(purpose: :guest_order_claim, expires_in: 90.days)

    get claim_order_path(claim_token: token)
    assert_response :success
    assert_select "main", text: /adresse e-mail utilisée/
    assert_not_includes css_select("main").sole.text, order.shipping_address

    post user_registration_path, params: { user: { email: order.customer_email, password: "password123", password_confirmation: "password123" } },
      headers: { "HTTP_X_SVL_ACCOUNT_MODAL" => "1" }
    user = User.find_by!(email: order.customer_email)
    assert_equal claim_order_path(claim_token: token), response.parsed_body.fetch("location")
    assert_nil order.reload.user_id
    post claim_order_path, params: { claim_token: token }
    assert_nil order.reload.user_id
    get order_history_path
    assert_select "main", text: /Confirmez votre adresse/
    get order_path(order)
    assert_response :not_found

    get user_confirmation_path(confirmation_token: user.confirmation_token)
    assert_not user.reload.confirmed?
    post confirm_user_confirmation_path, params: { confirmation_token: user.confirmation_token }
    assert user.reload.confirmed?
    get claim_order_path(claim_token: token)
    assert_select "main button", "Ajouter cette commande"
    assert_nil order.reload.user_id
    post claim_order_path, params: { claim_token: token }
    assert_redirected_to order_path(order)
    assert_equal user, order.reload.user
    assert_nil another_order.reload.user_id

    post claim_order_path, params: { claim_token: token }
    assert_redirected_to order_path(order)
    get order_history_path
    assert_select "main a[href=?]", order_path(order), count: 1
    assert_select "main a[href=?]", order_path(another_order), count: 0

    sign_in users(:customer)
    get claim_order_path(claim_token: token)
    assert_select "main button", text: "Ajouter cette commande", count: 0
    get order_path(order)
    assert_response :not_found
    get order_history_path
    assert_select "main a[href=?]", order_path(order), count: 0
  end

  test "a different verified email and an expired or wrong-purpose link cannot attach the order" do
    order = orders(:guest)
    order.update!(status: :paid, paid_at: Time.current)
    sign_in users(:customer)
    token = order.signed_id(purpose: :guest_order_claim, expires_in: 90.days)
    post claim_order_path, params: { claim_token: token }
    assert_nil order.reload.user_id
    order.update!(customer_email: users(:customer).email)
    wrong_purpose = order.signed_id(purpose: :other, expires_in: 90.days)
    expired = order.signed_id(purpose: :guest_order_claim, expires_in: 1.second)
    travel 2.seconds do
      [ wrong_purpose, expired ].each do |value|
        post claim_order_path, params: { claim_token: value }
        assert_nil order.reload.user_id
      end
    end
  end
end
