require "net/http"
require "json"
require "openssl"
require "timeout"

module Delivery
  # Fixed HTTPS origins. Only Orders import may write; never creates labels or shipments.
  class HttpJson
    ORIGINS = {
      points: "https://panel.sendcloud.sc/api/v3/",
      shipping: "https://panel.sendcloud.sc/api/v3/",
      orders: "https://panel.sendcloud.sc/api/v3/"
    }.freeze
    MAX_BYTES = 2 * 1024 * 1024

    def initialize(service:, authorization: nil, http_factory: ->(uri) { Net::HTTP.new(uri.host, uri.port, nil) })
      @service, @authorization, @http_factory = service, authorization, http_factory
    end

    def inspect
      "#<Delivery::HttpJson service=#{@service}>"
    end

    # Optional block exposes only the Link header, for bounded list pagination.
    def get(path, params = {}, &block)
      request_json(:get, path, params, &block)
    end

    def post(path, body = {})
      request_json(:post, path, body)
    end

    private

    def request_json(method, path, data)
      if ApplicationRecord.connection.transaction_open?
        fail!(:sql_transaction, "La vérification externe doit être effectuée hors transaction SQL.")
      end
      allowed = case @service
      when :points
        method == :get ? path.match?(/\Aservice-points(?:\/[A-Za-z0-9][A-Za-z0-9_.-]{0,79})?\z/) :
          path.match?(/\Aservice-points\/[A-Za-z0-9][A-Za-z0-9_.-]{0,79}\/check-availability\z/)
      when :shipping
        method == :get ? path == "contracts" : path == "shipping-options"
      when :orders
        method == :get ? (%w[integrations orders shipments].include?(path) || path.match?(/\Aorders\/[1-9]\d{0,18}\z/)) : path == "orders"
      end
      fail!(:invalid_request, "La requête de livraison est invalide.") unless allowed
      uri = URI.join(ORIGINS.fetch(@service), path)
      uri.query = URI.encode_www_form(data) if method == :get && data.any?
      http = @http_factory.call(uri)
      http.use_ssl = true
      http.verify_mode = OpenSSL::SSL::VERIFY_PEER
      http.open_timeout = 3
      http.read_timeout = 5
      http.write_timeout = 3
      http.max_retries = 0
      request = method == :get ? Net::HTTP::Get.new(uri) : Net::HTTP::Post.new(uri)
      request["Accept"] = "application/json"
      request["Accept-Encoding"] = "identity"
      request["Authorization"] = @authorization if @authorization
      if method == :post
        request["Content-Type"] = "application/json"
        request.body = JSON.generate(data)
      end
      body = +""
      Timeout.timeout(10) do
        http.request(request) do |response|
          validate_status!(response.code.to_i, method: method)
          fail!(:invalid_response, "Le service a renvoyé une réponse inexploitable.") unless response["content-type"].to_s.split(";").first == "application/json"
          fail!(:response_too_large, "La réponse du service de livraison est trop volumineuse.") if response["content-length"].to_i > MAX_BYTES
          yield response["link"] if block_given?
          response.read_body do |chunk|
            body << chunk
            fail!(:response_too_large, "La réponse du service de livraison est trop volumineuse.") if body.bytesize > MAX_BYTES
          end
        end
      end
      JSON.parse(body, max_nesting: 40)
    rescue JSON::ParserError, EncodingError
      fail!(:invalid_response, "Le service a renvoyé une réponse JSON invalide.")
    rescue Timeout::Error, IOError, SocketError, SystemCallError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse
      fail!(:network_error, "Le service de livraison ne répond pas. Veuillez réessayer plus tard.")
    end

    def validate_status!(status, method:)
      return if status == 200 || (@service == :orders && method == :post && status == 201)
      if @service == :shipping && method == :post && [ 400, 422 ].include?(status)
        fail!(:shipping_option_rejected, "Sendcloud n’a pas confirmé le devis de livraison. Réessayez ou choisissez un autre mode de livraison.")
      end
      code, message = case status
      when 401 then [ :authentication_failed, "Les identifiants du service de livraison ne sont pas acceptés. Contactez l’administrateur." ]
      when 403 then [ :access_denied, "Cette fonctionnalité de livraison n’est pas accessible à cette intégration." ]
      when 404 then [ :not_found, "Ce point relais n’existe plus. Relancez la recherche." ]
      when 429 then [ :rate_limited, "Le service de livraison reçoit trop de demandes. Réessayez plus tard." ]
      when 500..599 then [ :upstream_error, "Le service de livraison est temporairement indisponible." ]
      else [ :invalid_response, "La demande de livraison n’a pas pu être vérifiée auprès du service." ]
      end
      message = "La ressource Sendcloud est introuvable." if @service == :orders && status == 404
      fail!(code, message)
    end

    def fail!(code, message)
      raise Preparation::Error.new(message, code: code), cause: nil
    end
  end
end
