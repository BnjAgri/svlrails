class PagesController < ApplicationController
  layout "public"

  def terms
    @terms = SalesTerms.text
    respond_to do |format|
      format.html
      format.text { send_data @terms, type: "text/plain; charset=utf-8", filename: "cgv-#{SalesTerms::VERSION}.txt" }
    end
  end

  def questions
  end

  def farm
  end

  def consumption
  end

  def composition
    @spirathlon = Product.publicly_visible.find_by(sku: Product::SPIRATHLON_SKU)
  end
end
