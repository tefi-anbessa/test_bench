FactoryBot.define do
  factory :data_snapshot do
    association :transition_event, factory: :workflow_transition_event
    full_snapshot { true }
    data { [{ "id" => 1, "value" => "factory default" }] }
    schema_version { "1" }
  end
end
