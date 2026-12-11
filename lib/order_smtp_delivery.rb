require "mail"
require "net/smtp"

# Keep Mail's SMTP transport; redact server replies before Action Mailer logs them
# or Solid Queue persists them. A failure remains visible and requires review.
class OrderSmtpDelivery < Mail::SMTP
  class Error < StandardError; end

  def deliver!(mail)
    super
  rescue Net::SMTPError, Timeout::Error, IOError, SocketError, SystemCallError, OpenSSL::SSL::SSLError => error
    reason = case error
    when Net::SMTPAuthenticationError then "authentification refusée"
    when Net::SMTPServerBusy then "service temporairement indisponible"
    else "résultat à vérifier avant toute reprise"
    end
    raise Error, "Envoi SMTP impossible : #{reason}. Vérifiez la configuration et le job concerné.", cause: nil
  end
end
