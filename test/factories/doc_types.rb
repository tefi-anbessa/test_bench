FactoryBot.define do
  factory :doc_type do
    # Attributes
    # data_snapshot, not file (the generator's own CLI-driven default) -
    # :file requires every issue created under it to have a file attached
    # (see Issue#file's conditional presence validation), which would
    # otherwise ripple into every other test's issue factory calls across
    # the suite. Tests that specifically need :file storage override this
    # explicitly.
    storage_type { "data_snapshot" }
    association :discipline
    association :compliance_strategy
    sequence(:code) { |n| "D#{n}" }
    name { 'Standard Operating Procedure' } # Provide default value for required field
    description { "Factory generated document type." }
  end
end
