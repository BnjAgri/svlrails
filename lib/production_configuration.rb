# Runtime checks report names only; never interpolate configuration values.
module ProductionConfiguration
  GMAIL_ACCOUNT = "spirulineventoux@gmail.com".freeze
  GMAIL_DEFAULTS = {
    "SMTP_ADDRESS" => "smtp.gmail.com", "SMTP_PORT" => "587", "SMTP_AUTHENTICATION" => "plain",
    "SMTP_USERNAME" => GMAIL_ACCOUNT, "MAILER_FROM" => GMAIL_ACCOUNT, "ADMIN_EMAIL" => GMAIL_ACCOUNT
  }.freeze
  REQUIRED_ENV = %w[DATABASE_URL APP_HOST SMTP_ADDRESS SMTP_DOMAIN SMTP_USERNAME SMTP_PASSWORD].freeze

  def self.gmail_environment(env:)
    GMAIL_DEFAULTS.merge("SMTP_DOMAIN" => env["APP_HOST"]).merge(env.to_h)
  end

  def self.gmail_smtp_settings(env:, mailer_from:, admin_email:)
    validate!(env: env, mailer_from: mailer_from, admin_email: admin_email)
    invalid = %w[SMTP_ADDRESS SMTP_PORT SMTP_AUTHENTICATION SMTP_USERNAME].select { |name| env[name] != GMAIL_DEFAULTS.fetch(name) }
    invalid << "MAILER_FROM" unless mailer_from == GMAIL_ACCOUNT
    invalid << "ADMIN_EMAIL" unless admin_email == GMAIL_ACCOUNT
    raise ArgumentError, "Configuration Gmail incompatible : #{invalid.join(', ')}" if invalid.any?

    { address: env.fetch("SMTP_ADDRESS"), port: 587, domain: env.fetch("SMTP_DOMAIN"),
      user_name: env.fetch("SMTP_USERNAME"), password: env.fetch("SMTP_PASSWORD"), authentication: "plain",
      enable_starttls: :always, openssl_verify_mode: "peer", open_timeout: 5, read_timeout: 5 }
  end

  def self.validate!(env:, mailer_from:, admin_email:)
    missing = REQUIRED_ENV.select { |name| env[name].to_s.strip.empty? }
    missing << "MAILER_FROM (or email.from credentials)" if mailer_from.to_s.strip.empty?
    missing << "ADMIN_EMAIL (or email.admin credentials)" if admin_email.to_s.strip.empty?
    raise ArgumentError, "Missing production configuration: #{missing.join(', ')}" if missing.any?

    unless env.fetch("APP_HOST").match?(/\A[a-z0-9]+(?:[.-][a-z0-9]+)*\z/i)
      raise ArgumentError, "APP_HOST must be a hostname without scheme, port or path"
    end

    unless env.fetch("DATABASE_URL").match?(/\Apostgres(?:ql)?:\/\//)
      raise ArgumentError, "DATABASE_URL must be a PostgreSQL URL"
    end

    port = Integer(env.fetch("SMTP_PORT", "587"), exception: false)
    raise ArgumentError, "SMTP_PORT must be between 1 and 65535" unless port && (1..65535).cover?(port)

    threads = Integer(env.fetch("RAILS_MAX_THREADS", "3"), exception: false)
    raise ArgumentError, "RAILS_MAX_THREADS must be positive" unless threads && threads.positive?

    pool = Integer(env.fetch("DB_POOL", [ threads, 4 ].max.to_s), exception: false)
    unless pool && pool >= [ threads, 4 ].max
      raise ArgumentError, "DB_POOL must cover RAILS_MAX_THREADS and at least 4 Solid Queue connections"
    end
  end
end
