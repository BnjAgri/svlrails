require "test_helper"
require "minitest/mock"

class LegalAndRequestsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @old_adapter = OrderMailDeliveryJob.queue_adapter
    OrderMailDeliveryJob.queue_adapter = queue_adapter
    @old_from = Rails.application.config.x.order_email.from
    Rails.application.config.x.order_email.from = "spirulineventoux@gmail.com"
    @contact = { name: "Alice Exemple", email: "alice@example.test", message: "Une question sur ma commande.", order_reference: "" }
    @declaration = { name: "Alice Exemple", email: "alice@example.test", purchase_details: "Commande inconnue du système, un sachet de 100 g.\nJe souhaite me rétracter." }
  end

  teardown do
    OrderMailDeliveryJob.queue_adapter = @old_adapter
    Rails.application.config.x.order_email.from = @old_from
  end

  test "terms are accessible before purchase printable and downloadable while checkout stays closed" do
    [ root_path, cart_path, contact_path, withdrawal_path ].each do |path|
      get path
      assert_response :success
      assert_select "a[href=?]", terms_path, minimum: 1
      assert_select "a[href^='tel:'], input[type=tel], input[type=file]", count: 0
    end
    get terms_path
    assert_select "h1", "Conditions générales de vente"
    assert_select ".svl-legal .alert-warning", count: 0
    assert_select ".svl-legal a[href=?]", terms_path(format: :text), text: "Télécharger les conditions et le formulaire (texte)"
    assert_select ".svl-legal-guarantees", text: /deux ans.*vices cachés/m
    assert_select ".svl-legal h2", text: /Formulaire type de rétractation/, count: 0
    assert_select ".svl-legal", text: /Ouvrir le zip/i, count: 0
    assert_select ".svl-legal", text: /Benjamin Masson, entrepreneur individuel \(EI\), exploitant agricole — Spiruline Ventoux Luberon.*1784 chemin des Brunettes, 84210 Pernes-les-Fontaines.*SIREN 533 925 681.*spirulineventoux@gmail\.com/m
    assert_select ".svl-legal > p a[href='mailto:spirulineventoux@gmail.com']"
    assert_select ".svl-legal section h2", text: /\AArticle [1-6] — /, count: 6
    assert_select ".svl-legal > p a[href=?]", withdrawal_path, text: "Renoncer au contrat ici"
    article = css_select(".svl-legal section").find { |section| section.at_css("h2").text == "Article 5 — Rétractation" }
    assert article
    assert_select article, "p", count: 4
    assert_select article, "strong", text: "14 jours à compter de la réception"
    assert_select article, "strong", text: "14 jours"
    withdrawal_address = "https://www.spiruline-ventoux-luberon.fr/retractation"
    assert_select article, "a[href=?]", withdrawal_address, text: "Renoncer au contrat ici"
    assert_select article, "p", text: /un pot ou sachet ayant été ouvert/
    assert_select ".svl-legal", text: /Les prix sont indiqués en euros TTC/
    assert_select ".svl-legal", text: /À CONFIRMER/, count: 0
    assert_select ".svl-legal", text: /téléphone|médiateur/i, count: 0
    assert_includes response.body, SalesTerms::VERSION
    get terms_path(format: :text)
    assert_response :success
    assert_includes response.headers.fetch("Content-Disposition"), "cgv-#{SalesTerms::VERSION}.txt"
    assert_equal SalesTerms.text, response.body
    assert_includes response.body, "Renoncer au contrat ici (#{withdrawal_address})"
    assert_includes response.body, "ANNEXE — Formulaire type de rétractation"
    assert_includes response.body, "Point Relais ou Locker coûte 3,50 €"
    assert_includes response.body, "La livraison à domicile coûte 5,90 €"
    assert_includes response.body, "même si la commande comporte d’autres produits"
    assert_no_match(/commande en ligne[^.\n]*fermée/i, response.body)
    get commercial_checkout_path
    assert_response :forbidden
  end

  test "contact sends one owner email immediately when the honeypot is empty" do
    freeze_time do
      get contact_path
      assert_select "main a[href=?]", withdrawal_path, text: "Renoncer au contrat ici"
      assert_select "main form input:not([type=hidden]), main form textarea" do |fields|
        assert_equal %w[contact_request[message_topic] contact_request[name] contact_request[email] contact_request[order_reference] contact_request[message]], fields.map { |field| field["name"] }
      end
      assert_no_difference [ "Order.count", "WithdrawalRequest.count" ] do
        assert_difference "ActionMailer::Base.deliveries.size", 1 do
          perform_enqueued_jobs do
            post contact_path, params: { contact_request: @contact.merge(message_topic: "") }
            assert_redirected_to contact_path
          end
        end
      end
    end
    follow_redirect!
    assert_select "[role=status]", text: "Votre message a été transmis. Nous vous répondrons par e-mail."
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ "spirulineventoux@gmail.com" ], mail.to
    assert_equal [ @contact[:email] ], mail.reply_to
    assert_equal "Demande de contact — Spiruline Ventoux Luberon", mail.subject
    assert_includes mail.body.decoded, @contact[:message]
    assert_includes mail.body.decoded, "Non renseignée"
  end

  test "contact ignores an otherwise valid submission with a filled honeypot" do
    get contact_path
    assert_no_difference "ActionMailer::Base.deliveries.size" do
      assert_no_enqueued_jobs do
        post contact_path, params: { contact_request: @contact.merge(message_topic: "Fictif") }
      end
    end
    assert_response :ok
    assert_empty response.body
  end

  test "invalid contact sends nothing and preserves the fields" do
    assert_no_enqueued_jobs do
      post contact_path, params: { contact_request: @contact.merge(email: "invalid", message: "") }
      assert_response :unprocessable_content
      assert_select "#contact_request_name[value=?]", @contact[:name]
    end
  end

  test "withdrawal needs explicit confirmation then sends a dated receipt and owner copy once without changing orders" do
    original_orders = Order.order(:id).map(&:attributes)
    assert_no_difference "WithdrawalRequest.count" do
      assert_no_enqueued_jobs do
        post review_withdrawal_path, params: { withdrawal_request: @declaration }
        assert_response :success
        assert_select "button", text: "Confirmer la rétractation"
      end
    end
    token = css_select("input[name=declaration_token]").sole["value"]
    travel_to Time.utc(2026, 11, 16, 15, 12, 34) do
      assert_difference "WithdrawalRequest.count", 1 do
        assert_difference "ActionMailer::Base.deliveries.size", 2 do
          perform_enqueued_jobs do
            post withdrawal_path, params: { declaration_token: token, withdrawal_request: { email: "attacker@example.test" } }
            assert_response :success
          end
        end
      end
      record = WithdrawalRequest.find_by!(email: @declaration[:email])
      assert_equal Time.current, record.submitted_at
      assert_equal @declaration[:purchase_details], record.purchase_details
      assert record.notified_at
      assert_no_difference "WithdrawalRequest.count" do
        assert_no_enqueued_jobs { post withdrawal_path, params: { declaration_token: token } }
      end
      receipt, owner_copy = ActionMailer::Base.deliveries.last(2)
      [ receipt.text_part, owner_copy ].each do |part|
        assert_includes part.body.decoded, "16/11/2026 à 15:12:34 UTC"
        assert_includes part.body.decoded, @declaration[:purchase_details]
      end
      html = receipt.html_part.body.decoded
      assert_includes html, "16/11/2026 à 15:12:34 UTC"
      @declaration[:purchase_details].lines(chomp: true).each { |line| assert_includes html, "#{line}<br>" }
      assert receipt.attachments.sole.inline?
      assert_includes html, receipt.attachments.sole.url
      assert_equal "text/plain", owner_copy.mime_type
      assert_nil owner_copy.html_part
      assert_empty owner_copy.attachments
      assert_equal [ [ @declaration[:email] ], [ "spirulineventoux@gmail.com" ] ], ActionMailer::Base.deliveries.last(2).map(&:to)
    end
    assert_equal original_orders, Order.order(:id).map(&:attributes)
  end

  test "signed withdrawal confirmation cannot be forged or replayed after expiration" do
    assert_no_difference "WithdrawalRequest.count" do
      post withdrawal_path, params: { declaration_token: "forged" }
      assert_response :unprocessable_content
      post review_withdrawal_path, params: { withdrawal_request: @declaration }
      token = css_select("input[name=declaration_token]").sole["value"]
      travel 3.hours do
        post withdrawal_path, params: { declaration_token: token }
        assert_response :unprocessable_content
      end
    end
  end

  test "declaration survives an enqueue failure and retry retains its original timestamp" do
    post review_withdrawal_path, params: { withdrawal_request: @declaration }
    token = css_select("input[name=declaration_token]").sole["value"]
    failing_mail = Object.new
    failing_mail.define_singleton_method(:deliver_later) { raise ActiveJob::EnqueueError, "synthetic queue failure" }
    OrderMailer.stub(:withdrawal_received, failing_mail) do
      post withdrawal_path, params: { declaration_token: token }
      assert_response :service_unavailable
    end
    record = WithdrawalRequest.find_by!(email: @declaration[:email])
    assert_nil record.notified_at
    submitted_at = record.submitted_at
    travel 5.minutes do
      assert_no_difference "WithdrawalRequest.count" do
        assert_enqueued_jobs 2 do
          post withdrawal_path, params: { declaration_token: token }
          assert_response :success
        end
      end
    end
    assert_equal submitted_at, record.reload.submitted_at
    assert record.notified_at
  end

  test "both forms reject missing CSRF before enqueueing or saving" do
    previous = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    assert_no_enqueued_jobs do
      assert_no_difference "WithdrawalRequest.count" do
        post contact_path, params: { contact_request: @contact }
        assert_response :unprocessable_content
        post review_withdrawal_path, params: { withdrawal_request: @declaration }
        assert_response :unprocessable_content
        post withdrawal_path, params: { declaration_token: "forged" }
        assert_response :unprocessable_content
      end
    end
  ensure
    ActionController::Base.allow_forgery_protection = previous
  end
end
