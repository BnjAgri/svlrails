module Admin
  class AnnualReportsController < BaseController
    def show
      @year = Integer(params[:year].to_s, 10, exception: false) || Time.current.in_time_zone("Europe/Paris").year
      return head :bad_request unless (1..9998).cover?(@year)

      @report = AnnualReport.new(year: @year)
      respond_to do |format|
        format.html
        format.csv do
          unless @report.available?
            return render plain: @report.warnings.join("\n"), status: :service_unavailable
          end
          suffix = @report.warnings.any? ? "-partiel" : ""
          send_data @report.csv, filename: "bilan-rails-#{@year}#{suffix}.csv", type: "text/csv; charset=utf-8"
        end
      end
    end
  end
end
