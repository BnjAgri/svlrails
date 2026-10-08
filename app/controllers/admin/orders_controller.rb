module Admin
  class OrdersController < BaseController
    def index
      @status = params[:status].presence if Order.statuses.key?(params[:status])
      @orders = Order.order(created_at: :desc, id: :desc)
      @orders = @orders.where(status: @status) if @status
    end

    def show
      @order = Order.find(params[:id])
      @items = @order.order_items.includes(:product).order(:id)
    end
  end
end
