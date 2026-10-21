module Admin
  class OrdersController < BaseController
    def index
      @status = params[:status].presence if Order.statuses.key?(params[:status])
      @orders = Order.order(created_at: :desc, id: :desc)
      @orders = @orders.where(status: @status) if @status
    end

    def show
      load_order
    end

    # Local calculation only: no shipment API, persistence or status transition.
    def prepare_parcel
      response.headers["Cache-Control"] = "no-store"
      load_order
      @packaging = Delivery::PackagingSelector.load.for_order_items(@items)
      @weight_grams_input = params[:weight_grams] if params[:weight_grams].is_a?(String)
      @parcel_preparation = Delivery::SendcloudParcelPreparation.new.call(selection: @packaging, weight_grams: params[:weight_grams])
      @parcel_prepared = true
      render :show
    rescue Delivery::Preparation::Error => error
      @parcel_preparation_error = error.message
      render :show, status: :unprocessable_entity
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

    def load_order
      @order = Order.find(params[:id])
      @items = @order.order_items.includes(:product).order(:id)
    end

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
