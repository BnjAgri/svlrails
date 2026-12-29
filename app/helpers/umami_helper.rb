require "public_suffix"

module UmamiHelper
  def umami_page
    site = UmamiJob.website(request.host)
    return unless site && request.get? && response.successful?

    path = case controller_path
    when "home" then root_path
    when "pages" then public_send("#{action_name}_path")
    when "stockists" then stockists_path
    when "articles" then @article ? public_article_path(@article) : blog_path
    when "products" then @product ? shop_product_path(@product.slug) : shop_path
    when "carts" then cart_path
    when "commercial_checkouts" then commercial_checkout_path if action_name == "show" && @cart
    end
    return unless path

    event = case controller_path
    when "products" then @product ? "view_product" : "view_shop"
    when "carts" then "view_cart"
    when "commercial_checkouts" then "begin_checkout"
    end
    added = flash[:umami_add] if controller_path == "carts"
    tag.span(hidden: true, data: { umami_site: site, path: path, event: event, product: @product&.sku,
      added: added, referrer: umami_referrer })
  end

  private

  def umami_referrer
    source = URI.parse(request.referer.to_s)
    return unless source.is_a?(URI::HTTP) && source.host && !source.userinfo

    domain = PublicSuffix.domain(source.host.downcase, default_rule: nil, ignore_private: true)
    return if domain.nil? || %w[spiruline-ventoux-luberon.fr stripe.com].include?(domain)

    "https://#{domain}"
  rescue URI::InvalidURIError
    nil
  end
end
