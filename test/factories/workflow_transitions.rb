FactoryBot.define do
  factory :workflow_transition, class: "Workflows::Transition" do
    association :from_stage, factory: :workflow_stage
    # Defaults to a second stage on the *same* workflow as from_stage,
    # matching Workflows::Transition's own same-workflow validation.
    to_stage { association :workflow_stage, workflow: from_stage.workflow }
    sequence(:name) { |n| "Transition #{n}" }
    comment_required { false }
  end
end
