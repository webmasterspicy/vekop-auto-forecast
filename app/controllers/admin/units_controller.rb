module Admin
  # Master data: units of measure.
  class UnitsController < BaseController
    before_action :load_unit, only: %i[edit update destroy]

    def index
      @units = Unit.all
    end

    def new
      @unit = Unit.new
    end

    def create
      @unit = Unit.new(unit_params)
      if @unit.save
        redirect_to admin_units_path, notice: "Unit #{@unit.code} has been created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @unit.update(unit_params)
        redirect_to admin_units_path, notice: "Unit #{@unit.code} has been updated."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      @unit.destroy
      redirect_to admin_units_path, notice: "Unit #{@unit.code} has been deleted."
    end

    private

    def load_unit
      @unit = Unit.find(params[:id])
    end

    def unit_params
      params.expect(unit: %i[code name])
    end
  end
end
