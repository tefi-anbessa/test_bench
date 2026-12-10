FactoryBot.define do
  factory :location, class: Location do
    # Associations
    parent { nil }
    association :project

    # Attributes
    sequence(:name) { |n| "Location Name#{n}" }
    description { Faker::Lorem.paragraph(sentence_count: 2) }
    exposure { "other" }
    exposure_notes { Faker::Lorem.sentence }
    corrosivity { "other" }
    corrosivity_notes { Faker::Lorem.sentence }
  end
end
