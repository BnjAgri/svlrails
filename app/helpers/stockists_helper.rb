module StockistsHelper
  def stockist_directions_url(destination)
    "https://www.google.com/maps/dir/?#{URI.encode_www_form(api: 1, destination:)}"
  end
end
