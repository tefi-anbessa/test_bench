class CreateChangeManagementProposal < ActiveRecord::Migration[8.0]
  def change
    create_table :change_management_proposals do |t|
      t.text :description
      t.text :cost_benefit_analysis
      t.text :risk_assessment
      t.text :engineering_design
      t.references :request, foreign_key: { to_table: :change_management_requests }, null: false,
        index: { unique: true }
      t.references :discipline, foreign_key: true, null: false
      t.references :workflow, foreign_key: true, null: false
      t.references :current_stage, foreign_key: { to_table: :workflow_stages }
      t.timestamps
    end
  end
end