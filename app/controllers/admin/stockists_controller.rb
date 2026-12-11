module Admin
  class StockistsController < BaseController
    before_action :set_stockist, only: [ :edit, :update, :destroy ]

    def index
      @stockists = Stockist.order(:city, :name, :id)
    end

    def new
      @stockist = Stockist.new
    end

    def create
      @stockist = Stockist.new(stockist_params)
      if @stockist.save
        redirect_to admin_stockists_path, notice: "Point de vente ajouté.", status: :see_other
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @stockist.update(stockist_params)
        redirect_to admin_stockists_path, notice: "Point de vente mis à jour.", status: :see_other
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      @stockist.destroy!
      redirect_to admin_stockists_path, notice: "Point de vente supprimé.", status: :see_other
    end

    private

    def set_stockist
      @stockist = Stockist.find(params[:id])
    end

    def stockist_params
      params.require(:stockist).permit(:name, :address, :city, :website_url, :latitude, :longitude, :visible)
    end
  end
end
