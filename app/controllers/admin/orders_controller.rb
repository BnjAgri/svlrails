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

    def mark_sent
      transition_order(:mark_sent!, "Order marked as sent.")
    end

    def mark_done
      transition_order(:mark_done!, "Order marked as completed.")
    end

    def cancel
      transition_order(:cancel!, "Order cancelled.")
    end

    private

    def transition_order(action, notice)
      @order = Order.find(params[:id])
      changed = OrderWorkflow.new(@order).public_send(action)
      redirect_to admin_order_path(@order), status: :see_other,
        notice: changed ? notice : "Order is already in that status."
    rescue OrderWorkflow::InvalidTransition => error
      @items = @order.order_items.includes(:product).order(:id)
      flash.now[:alert] = error.message
      render :show, status: :unprocessable_entity
    end
  end
end
