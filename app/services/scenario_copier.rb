# Starts a new plan from an existing one, optionally keeping its base data
# (products and monthly actuals) and/or its hierarchy (product groups,
# assignments and seasonal settings). The source plan can be archived.
class ScenarioCopier
  def initialize(source, name:, with_data: true, with_hierarchy: true, archive_source: false, horizon: nil)
    @source = source
    @name = name
    @with_data = with_data
    @with_hierarchy = with_hierarchy
    @archive_source = archive_source
    @horizon = horizon
  end

  def call
    Scenario.transaction do
      copy = @source.user.scenarios.create!(
        name: @name, description: @source.description, horizon: @horizon || @source.horizon, copied_from: @source
      )
      group_map = @with_hierarchy ? copy_groups(copy) : {}
      copy_products(copy, group_map) if @with_data
      @source.archive! if @archive_source && @source.active?
      copy
    end
  end

  private

  def copy_groups(copy)
    map = {}
    # parents first so that sub-groups can point at the copied parent
    @source.product_groups.includes(:seasonal_indices).sort_by { |g| g.parent_id ? 1 : 0 }.each do |group|
      new_group = copy.product_groups.create!(
        code: group.code, name: group.name, seasonality_setting: group.seasonality_setting,
        method_setting: group.method_setting, history_start: group.history_start,
        parent: group.parent_id ? map[group.parent_id] : nil
      )
      copy_user_indices(group, new_group)
      map[group.id] = new_group
    end
    map
  end

  def copy_products(copy, group_map)
    @source.products.includes(:observations, :seasonal_indices).each do |product|
      new_product = copy.products.create!(
        code: product.code, name: product.name, unit_id: product.unit_id,
        seasonality_setting: @with_hierarchy ? product.seasonality_setting : "auto",
        method_setting: @with_hierarchy ? product.method_setting : "auto",
        history_start: @with_hierarchy ? product.history_start : nil,
        product_group: group_map[product.product_group_id]
      )
      rows = product.observations.map do |o|
        { product_id: new_product.id, period: o.period, value: o.value, interpolated: o.interpolated }
      end
      Observation.insert_all(rows, record_timestamps: false) if rows.any?
      copy_user_indices(product, new_product) if @with_hierarchy
    end
  end

  def copy_user_indices(from, to)
    values = from.own_user_indices
    to.replace_user_indices!(values) if values
  end
end
