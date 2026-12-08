# frozen_string_literal: true

class AddCodeToWorkflowStagesTransitionsAndSteps < ActiveRecord::Migration[8.0]
  def change
    add_column :workflow_stages, :code, :string
    add_column :workflow_transitions, :code, :string
    add_column :compliance_strategy_steps, :code, :string
  end
end
