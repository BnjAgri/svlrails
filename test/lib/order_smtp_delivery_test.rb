require "test_helper"
require "minitest/mock"
require "net/smtp"

class OrderSmtpDeliveryTest < ActiveSupport::TestCase
  test "SMTP authentication temporary TLS and network failures never expose raw replies" do
    [ Net::SMTPAuthenticationError, Net::SMTPServerBusy, Net::SMTPFatalError, Net::OpenTimeout,
      IOError, SocketError, OpenSSL::SSL::SSLError ].each do |error_class|
      transport = OrderSmtpDelivery.new({})
      transport.stub(:start_smtp_session, ->(*) { raise error_class, "CONFIDENTIEL_SIMULE" }) do
        error = assert_raises(OrderSmtpDelivery::Error) { transport.deliver!(Mail.new) }
        assert_includes error.message, "Envoi SMTP impossible"
        refute_includes error.full_message, "CONFIDENTIEL_SIMULE"
        assert_nil error.cause
      end
    end
  end
end
