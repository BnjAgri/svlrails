module Admin
  class DeliveryPreviewsController < BaseController
    layout "public"
    helper ProductsHelper

    before_action :prepare_preview

    def show
      @request = Delivery::Request.new
    end

    def create
      @request = Delivery::Request.new(delivery_params)
      @listing = @preparation.search(@request, owner: preview_owner)
      render :show
    rescue Delivery::Preparation::Error => error
      @error = error.message
      render :show, status: :unprocessable_content
    end

    def select
      @request = Delivery::Request.new(delivery_params)
      @selection = @preparation.select(@request, token: params[:selection_token], owner: preview_owner)
      render :show
    rescue Delivery::Preparation::Error => error
      @error = error.message
      render :show, status: :unprocessable_content
    end

    private

    def prepare_preview
      response.headers["Cache-Control"] = "private, no-store"
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      @preparation = Delivery::Preparation.build
      @policy = @preparation.policy
    end

    def delivery_params
      params.require(:delivery).permit(*Delivery::Request::FIELDS)
    end

    def preview_owner
      session[:delivery_preview_owner] ||= SecureRandom.hex(32)
    end
  end
end
