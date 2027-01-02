FactoryBot.define do
  factory :instrument_temperature_gauge, class: Instrument::TemperatureGauge do
    # Tag can be passed explicitly, if not tag will be created.
    # If discipline is passed, tag will be created on that discipline.
    # Otherwise, tag will be created on a new project with a matching discipline.
    transient do
      tag { nil }
      discipline { nil }
    end
    # Associations

    # Attributes
    sensor_type { "bimetallic" }
    temperature_unit { "celsius" }
    range_min { 0.0 }
    range_max { 100.0 }
    stem_length { "mm100" }
    stem_type { "straight" }
    dial_size { "mm100" }
    connection_type { "npt" }
    connection_size { "in_1_2" }
    case_material { "stainless_steel" }
    wetted_material { "ss316" }
    ingress_protection { "65" }
    accessories { { "Thermowell" => "Required" } }
    notes { Faker::Lorem.paragraph(sentence_count: 2) }

    # Create tag association in a single transaction
    after(:build) do |temperature_gauge, evaluator|
      unless temperature_gauge.tag
        if evaluator.tag
          # Use provided tag, but ensure it's not already associated
          if evaluator.tag.tagable.present?
            raise "Tag is already associated with another record: #{evaluator.tag.tagable_type}##{evaluator.tag.tagable_id}"
          end
          temperature_gauge.tag = evaluator.tag
        elsif evaluator.discipline
          temperature_gauge.tag = create(:tag, :unique_tag, discipline: evaluator.discipline)
        else
          # Create project with auto-created disciplines
          project = create(:project)
          discipline = project.disciplines.find_by(name: temperature_gauge.class.module_parent_name) ||
               create(:discipline, name: temperature_gauge.class.module_parent_name, project: project)
          temperature_gauge.tag = create(:tag, :unique_tag, discipline: discipline)
        end
      end
    end
  end
end
