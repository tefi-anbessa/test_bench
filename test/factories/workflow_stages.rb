FactoryBot.define do
  factory :workflow_stage, class: "Workflows::Stage" do
    association :workflow
    sequence(:name) { |n| "Stage #{n}" }
    sequence(:position) { |n| n }
    initial { false }
    required_role { "designer" }
  end
end
