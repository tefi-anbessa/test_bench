# frozen_string_literal: true

# Pure namespace for Workflows::Stage/Transition/TransitionEvent - never a
# model in its own right (that's Workflow, singular, a separate real
# class) - mirrors ChangeManagement's own role for ChangeManagement::Request.
module Workflows
  def self.table_name_prefix
    "workflow_"
  end
end
