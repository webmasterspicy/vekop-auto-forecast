# "Basic parameters that influence the forecast, with per-product and combined
# parameterisation" (application 8.2 B): besides seasonality, products and
# groups can fix the forecast method and ignore history before a given month.
class AddForecastParameters < ActiveRecord::Migration[8.1]
  def change
    change_table :products, bulk: true do |t|
      t.string :method_setting, null: false, default: "auto"
      t.date :history_start
    end

    change_table :product_groups, bulk: true do |t|
      t.string :method_setting, null: false, default: "auto"
      t.date :history_start
    end

    change_table :forecast_results, bulk: true do |t|
      t.string :method_source
      t.text :method_note
      t.date :history_start
    end
  end
end
