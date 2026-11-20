module StockistsHelper
  def stockist_directions_url(stockist)
    "https://www.google.com/maps/dir/?#{URI.encode_www_form(api: 1, destination: stockist.full_address)}"
  end
end
