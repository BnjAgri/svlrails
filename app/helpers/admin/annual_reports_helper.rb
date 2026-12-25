module Admin::AnnualReportsHelper
  def annual_report_value(key, value)
    return "Indisponible" if value.nil?
    return value if key == :orders

    number_to_currency(BigDecimal(value.to_s) / 100, unit: "€", format: "%n %u", separator: ",", delimiter: " ")
  end
end
