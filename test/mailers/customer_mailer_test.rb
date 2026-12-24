require "test_helper"

class CustomerMailerTest < ActionMailer::TestCase
  setup do
    @previous_url_options = CustomerMailer.default_url_options
    CustomerMailer.default_url_options = { host: "boutique.example.test", protocol: "https" }
  end

  teardown do
    CustomerMailer.default_url_options = @previous_url_options
  end

  test "confirmation and reconfirmation preserve the token and the destination" do
    user = User.new(first_name: "Camille", email: "camille@example.test", unconfirmed_email: "nouvelle@example.test")
    [ user.email, user.unconfirmed_email ].each do |address|
      message = CustomerMailer.confirmation_instructions(user, "confirmation-fictive", to: address)
      assert_equal [ address ], message.to
      assert_equal "Confirmez votre adresse email", message.subject
      assert_buyer_content(message, "Bonjour Camille,", "confirmation_token=confirmation-fictive")
      assert_includes message.html_part.body.decoded, "Benjamin, artisan spirulinier"
      assert_includes message.text_part.body.decoded, "Benjamin, artisan spirulinier"
    end
  end

  test "password reset greets a customer without a first name without exposing the email in the body" do
    user = User.new(email: "camille@example.test")
    message = CustomerMailer.reset_password_instructions(user, "reinitialisation-fictive")

    assert_equal [ user.email ], message.to
    assert_equal "Réinitialisez votre mot de passe", message.subject
    assert_buyer_content(message, "Bonjour,", "reset_password_token=reinitialisation-fictive")
    refute_includes message.html_part.body.decoded, user.email
    refute_includes message.text_part.body.decoded, user.email
  end

  private

  def assert_buyer_content(message, greeting, query)
    logo = message.attachments.sole
    assert logo.inline?
    assert_equal "Logo_footer.png", logo.filename
    html = message.html_part.body.decoded
    assert_includes html, "src=\"#{logo.url}\""
    assert_includes html, "<h1"
    [ html, message.text_part.body.decoded ].each do |part|
      assert_includes part, greeting
      assert_includes part, query
    end
  end
end
