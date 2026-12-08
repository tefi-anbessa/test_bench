FactoryBot.define do
  factory :compliance_strategy do
    sequence(:code) { |n| "factory_strategy_#{n}" }
    sequence(:name) { |n| "Factory Strategy #{n}" }
  end
end
