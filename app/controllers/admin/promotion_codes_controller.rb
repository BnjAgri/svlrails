module Admin
  class PromotionCodesController < BaseController
    before_action :set_promotion_code, only: [ :edit, :update ]

    def index
      @promotion_codes = PromotionCode.order(created_at: :desc, id: :desc)
      @confirmed_counts = PromotionCodeRedemption.group(:promotion_code_id).count
    end

    def new
      @promotion_code = PromotionCode.new
    end

    def create
      @promotion_code = PromotionCode.new(promotion_code_params)
      if @promotion_code.save
        redirect_to admin_promotion_codes_path, notice: "Code promotionnel créé.", status: :see_other
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @promotion_code.update(promotion_code_params)
        redirect_to admin_promotion_codes_path, notice: "Code promotionnel mis à jour.", status: :see_other
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_promotion_code
      @promotion_code = PromotionCode.find(params[:id])
    end

    def promotion_code_params
      params.require(:promotion_code).permit(:code, :discount_percent, :fixed_amount_cents,
        :starts_at, :ends_at, :minimum_subtotal_cents, :max_uses, :once_per_customer, :active)
    end
  end
end
