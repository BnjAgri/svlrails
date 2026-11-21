module ApplicationHelper
  def canonical_site_url(path)
    "https://www.spiruline-ventoux-luberon.fr#{path}"
  end

  def canonical_image_url(source)
    image_url(source, host: canonical_site_url(""))
  end
end
