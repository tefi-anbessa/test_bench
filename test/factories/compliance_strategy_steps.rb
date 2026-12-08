FactoryBot.define do
  factory :compliance_strategy_step, class: "ComplianceStrategies::Step" do
    association :compliance_strategy
    # Self-contained by default - its own workflow with an initial stage,
    # so Issue#set_initial_stage always has somewhere to go without every
    # caller having to wire one up by hand.
    workflow do
      wf = create(:workflow)
      create(:workflow_stage, workflow: wf, initial: true)
      wf
    end
    sequence(:name) { |n| "Milestone #{n}" }
    sequence(:position) { |n| n }
  end
end
