require "csv"

module Admin
  class CustomersController < BaseController
    PAGE_SIZE = 25

    before_action :load_directory, only: [ :index, :export ]

    def index
      @result_count = @rows.except(:select, :order).count
      @page_count = [ (@result_count.fdiv(PAGE_SIZE)).ceil, 1 ].max
      @page = (Integer(params[:page].to_s, 10, exception: false) || 1).clamp(1, @page_count)
      @customers = @rows.offset((@page - 1) * PAGE_SIZE).limit(PAGE_SIZE).to_a
    end

    def show
      @guest = params[:group] == "guests"
      directory = CustomerDirectory.new(guests: @guest, search: nil, sort: nil, direction: nil)
      if @guest
        paid_guests = CustomerDirectory.guest_orders
        @customer = paid_guests.find(params[:id])
        @email = @customer.customer_email.strip.downcase
        @metrics = directory.rows.where("directory.email = ?", @email).first!
        @name = [ @customer.shipping_first_name, @customer.shipping_last_name ].compact_blank.join(" ")
        @orders = paid_guests.where("#{CustomerDirectory::GUEST_EMAIL} = ?", @email)
      else
        @customer = User.find(params[:id])
        @metrics = directory.rows.where("directory.id = ?", @customer.id).first!
        @email = @customer.email
        @name = [ @customer.first_name, @customer.last_name ].compact_blank.join(" ")
        @orders = @customer.orders.commercial_sales
      end
      @orders = @orders.order(created_at: :desc, id: :desc)
    end

    def export
      csv = CSV.generate("\uFEFF", col_sep: ";", row_sep: "\r\n") do |file|
        identity = %w[nom prenom email]
        identity += %w[inscription confirmation] unless @guests
        file << identity + %w[derniere_commande_payee commandes_payees ca_ttc_eur panier_moyen_ttc_eur]
        @rows.each do |row|
          values = [ row.last_name, row.first_name, row.email ].map { |value| spreadsheet_text(value) }
          values += [ csv_date(row.registered_at), row.confirmed_at ? "Confirmé" : "Non confirmé" ] unless @guests
          file << values + [ csv_date(row.last_paid_at), row.order_count, csv_money(row.total_cents), csv_money(row.average_cents) ]
        end
      end
      send_data csv, filename: @guests ? "acheteurs-invites.csv" : "clients.csv", type: "text/csv; charset=utf-8"
    end

    private

    def load_directory
      @guests = params[:group] == "guests"
      @search = params[:customer_search].is_a?(String) ? params[:customer_search].strip.first(254) : ""
      directory = CustomerDirectory.new(guests: @guests, search: @search, sort: params[:sort], direction: params[:direction])
      @sort, @direction = directory.sort, directory.direction
      @directory_filters = { group: ("guests" if @guests), customer_search: @search.presence,
        sort: @sort, direction: @direction }.compact
      @rows = directory.rows
    end

    def spreadsheet_text(value)
      text = value.to_s
      text.match?(/\A(?:[\t\r\n]|[[:space:]\uFEFF]*[=+\-@＝＋－＠])/) ? "'#{text}" : text
    end

    def csv_date(time)
      time&.in_time_zone("Europe/Paris")&.strftime("%Y-%m-%d %H:%M")
    end

    def csv_money(cents)
      return if cents.nil?

      euros, remainder = cents.to_i.divmod(100)
      format("%d,%02d", euros, remainder)
    end
  end
end
