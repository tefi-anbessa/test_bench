class CreateComplianceStrategies < ActiveRecord::Migration[8.0]
  def change
    create_table :compliance_strategies do |t|
      t.references :project, null: false, foreign_key: true
      t.string :code, null: false
      t.string :name, null: false
      t.timestamps
    end
    add_index :compliance_strategies, [:project_id, :code], unique: true
  end
end
