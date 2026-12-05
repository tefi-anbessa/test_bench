# frozen_string_literal: true

# Pure namespace for ComplianceStrategies::Step - never a model in its own
# right (that's ComplianceStrategy, singular, a separate real class) -
# mirrors ChangeManagement's own role for ChangeManagement::Request.
module ComplianceStrategies
  def self.table_name_prefix
    "compliance_strategy_"
  end
end
