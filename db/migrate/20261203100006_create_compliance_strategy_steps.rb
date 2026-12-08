class CreateComplianceStrategySteps < ActiveRecord::Migration[8.0]
  def change
    create_table :compliance_strategy_steps do |t|
      t.references :compliance_strategy, null: false, foreign_key: true
      t.references :workflow, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :compliance_strategy_steps, [:compliance_strategy_id, :position], unique: true
  end
end
