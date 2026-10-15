module Admin
  class ProductsController < BaseController
    before_action :set_product, only: [ :edit, :update, :preview ]

    def index
      @products = Product.order(:name, :id)
    end

    def new
      @product = Product.new(active: false)
    end

    def create
      @product = Product.new(product_params)
      if @product.save
        redirect_to admin_products_path, notice: "Produit créé.", status: :see_other
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def preview
      @preview = true
      response.headers["Cache-Control"] = "private, no-store"
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      render "products/show", layout: "public"
    end

    def update
      if @product.update(product_params)
        redirect_to admin_products_path, notice: "Produit mis à jour.", status: :see_other
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_product
      @product = Product.find(params[:id])
    end

    def product_params
      params.require(:product).permit(:name, :slug, :sku, :short_description, :description,
        :net_weight_grams, :shipping_weight_grams, :packaging_type, :ingredients,
        :storage_instructions, :image_url, :image_alt, :price_cents, :active, :temporarily_unavailable)
    end
  end
end
