module Admin
  class CustomerDirectory
    GUEST_EMAIL = "LOWER(BTRIM(orders.customer_email))"
    TOTALS = "MAX(orders.paid_at) AS last_paid_at, COUNT(*) AS order_count, SUM(orders.total_cents) AS total_cents"
    SORTS = {
      "name" => "LOWER(last_name)", "first_name" => "LOWER(first_name)", "email" => "LOWER(email)",
      "registered" => "registered_at", "confirmed" => "(confirmed_at IS NOT NULL)", "last_order" => "last_paid_at",
      "orders" => "order_count", "revenue" => "total_cents", "average" => "average_cents"
    }.freeze

    def initialize(guests:, search:, sort:, direction:)
      @guests = guests
      @search = search
      @sort = SORTS.key?(sort) && (!guests || !%w[registered confirmed].include?(sort)) ? sort : "last_order"
      @direction = %w[asc desc].include?(direction) ? direction : "desc"
    end

    attr_reader :sort, :direction

    def rows
      model, source = @guests ? [ Order, guest_rows ] : [ User, account_rows ]
      rows = model.from(source, :directory).select("directory.*")
      if @search.present?
        pattern = "%#{model.sanitize_sql_like(@search)}%"
        rows = rows.where(<<~SQL.squish, pattern: pattern)
          email ILIKE :pattern OR CONCAT_WS(' ', first_name, last_name) ILIKE :pattern
            OR CONCAT_WS(' ', last_name, first_name) ILIKE :pattern
        SQL
      end
      rows.order(Arel.sql("#{SORTS.fetch(sort)} #{direction.upcase} NULLS LAST, id ASC"))
    end

    def self.guest_orders
      Order.verified_sales.where(user_id: nil).where.not(customer_email: [ nil, "" ])
    end

    private

    def account_rows
      totals = Order.verified_sales.where.not(user_id: nil).group(:user_id).select(:user_id, TOTALS)
      User.joins("LEFT JOIN (#{totals.to_sql}) AS totals ON totals.user_id = users.id")
        .where("NOT users.admin OR totals.user_id IS NOT NULL").select(<<~SQL.squish)
        users.id, users.first_name, users.last_name, users.email, users.created_at AS registered_at, users.confirmed_at,
        totals.last_paid_at, COALESCE(totals.order_count, 0) AS order_count, COALESCE(totals.total_cents, 0) AS total_cents,
        ROUND(totals.total_cents::numeric / totals.order_count) AS average_cents
      SQL
    end

    def guest_rows
      self.class.guest_orders.group(Arel.sql(GUEST_EMAIL)).select(<<~SQL.squish)
        (ARRAY_AGG(orders.id ORDER BY orders.paid_at DESC, orders.id DESC))[1] AS id, #{GUEST_EMAIL} AS email,
        (ARRAY_AGG(orders.shipping_first_name ORDER BY orders.paid_at DESC, orders.id DESC))[1] AS first_name,
        (ARRAY_AGG(orders.shipping_last_name ORDER BY orders.paid_at DESC, orders.id DESC))[1] AS last_name,
        #{TOTALS}, ROUND(AVG(orders.total_cents)) AS average_cents
      SQL
    end
  end
end
