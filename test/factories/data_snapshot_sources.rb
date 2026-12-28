FactoryBot.define do
  factory :data_snapshot_source do
    # The document is built with this source as its own, so the documents
    # factory doesn't build it a second one.
    document { association(:document, data_snapshot_source: instance) }
    content_model { "Electrical::Demand" }
  end
end
