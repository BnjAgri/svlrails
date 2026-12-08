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

    def transmit_to_sendcloud
      private_sendcloud_response
      load_order
      sendcloud_service.import!(order: @order, administrator: current_user, weight_grams: params[:weight_grams])
      redirect_to admin_order_path(@order), status: :see_other, notice: "Commande transmise à Sendcloud. Préparez et imprimez l’étiquette dans Sendcloud."
    rescue Delivery::Preparation::Error => error
      @sendcloud_error = error.message
      @weight_grams_input = params[:weight_grams] if params[:weight_grams].is_a?(String)
      render :show, status: :unprocessable_entity
    end

    def refresh_sendcloud_status
      private_sendcloud_response
      load_order
      @sendcloud_status = sendcloud_service.status(order: @order, administrator: current_user)
      render :show
    rescue Delivery::Preparation::Error
      @sendcloud_status = { label: "Suivi indisponible", checked_at: Time.current }
      render :show
    end

    def mark_sent
      transition_order(:mark_sent!, "Commande marquée comme expédiée.")
    end

    def mark_done
      transition_order(:mark_done!, "Commande marquée comme terminée.")
    end

    def cancel
      transition_order(:cancel!, "Commande annulée.")
    end

    private

    def private_sendcloud_response
      response.headers["Cache-Control"] = "no-store"
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      response.headers["Referrer-Policy"] = "no-referrer"
    end

    def sendcloud_service
      Delivery::SendcloudOrders.build
    end

    def load_order
      @order = Order.find(params[:id])
      @items = @order.order_items.includes(:product).order(:id)
    end

    def transition_order(action, notice)
      @order = Order.find(params[:id])
      changed = OrderWorkflow.new(@order).public_send(action)
      redirect_to admin_order_path(@order), status: :see_other,
        notice: changed ? notice : "La commande est déjà dans ce statut."
    rescue OrderWorkflow::InvalidTransition => error
      @items = @order.order_items.includes(:product).order(:id)
      flash.now[:alert] = error.message
      render :show, status: :unprocessable_entity
    end
  end
end
