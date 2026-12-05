FactoryBot.define do
  factory :workflow_transition_event, class: "Workflows::TransitionEvent" do
    association :transition, factory: :workflow_transition
    association :issuable, factory: :issue
    association :user
    comment { nil }
  end
end
