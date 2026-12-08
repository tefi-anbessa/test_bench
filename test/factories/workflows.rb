FactoryBot.define do
  factory :workflow do
    sequence(:name) { |n| "Factory Workflow #{n}" }
    sequence(:code) { |n| "factory_workflow_#{n}" }
  end
end
