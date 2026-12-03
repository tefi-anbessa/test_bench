FactoryBot.define do
  factory :workflow_stage do
    association :workflow
    sequence(:name) { |n| "Stage #{n}" }
    sequence(:position) { |n| n }
    initial { false }
  end
end
