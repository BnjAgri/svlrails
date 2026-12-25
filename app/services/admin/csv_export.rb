module Admin
  module CsvExport
    def self.text(value)
      text = value.to_s
      text.match?(/\A(?:[\t\r\n]|[[:space:]\uFEFF]*[=+\-@＝＋－＠])/) ? "'#{text}" : text
    end

    def self.money(cents)
      return if cents.nil?

      euros, remainder = cents.abs.divmod(100)
      format("%s%d,%02d", cents.negative? ? "-" : "", euros, remainder)
    end
  end
end
