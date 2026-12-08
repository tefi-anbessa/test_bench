class AddNotNullToDocTypesComplianceStrategyId < ActiveRecord::Migration[8.0]
  def up
    change_column_null :doc_types, :compliance_strategy_id, false
  end

  def down
    change_column_null :doc_types, :compliance_strategy_id, true
  end
end
