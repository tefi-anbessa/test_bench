FactoryBot.define do
  factory :location, class: Location do
    # Associations
    parent { nil }
    association :project

    # Attributes
    sequence(:name) { |n| "Location Name#{n}" }
    description { nil }
    exposure { "other" }
    exposure_notes { nil }
    corrosivity { "other" }
    corrosivity_notes { nil }
  end
end
