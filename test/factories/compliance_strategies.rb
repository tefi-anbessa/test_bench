FactoryBot.define do
  factory :compliance_strategy do
    association :project
    sequence(:code) { |n| "factory_strategy_#{n}" }
    sequence(:name) { |n| "Factory Strategy #{n}" }
  end
end
