class AddComplianceStrategyToDocTypes < ActiveRecord::Migration[8.0]
  def change
    add_reference :doc_types, :compliance_strategy, null: true, foreign_key: true
  end
end
