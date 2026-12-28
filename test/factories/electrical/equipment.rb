FactoryBot.define do
  factory :electrical_equipment, class: Electrical::Equipment do
    # Tag can be passed explicitly, if not tag will be created.
    # If discipline is passed, tag will be created on that discipline.
    # Otherwise, tag will be created on a new project with a matching discipline.
    transient do
      tag { nil }
      discipline { nil }
    end
    # Associations

    # Attributes
    equipment_type { "UPS" }
    ingress_protection { "00" }
    additional_data { {:power_rating_kva=>10, :power_rating_kw=>8, :input_voltage=>"400V 3-phase", :output_voltage=>"400V 3-phase", :battery_autonomy_minutes=>15, :topology=>"double_conversion"} }
    notes { "Test notes" }

    # Create tag association in a single transaction
    after(:build) do |equipment, evaluator|
      unless equipment.tag
        if evaluator.tag
          # Use provided tag, but ensure it's not already associated
          if evaluator.tag.tagable.present?
            raise "Tag is already associated with another record: #{evaluator.tag.tagable_type}##{evaluator.tag.tagable_id}"
          end
          equipment.tag = evaluator.tag
        elsif evaluator.discipline
          equipment.tag = create(:tag, :unique_tag, discipline: evaluator.discipline)
        else
          # Create project with auto-created disciplines
          project = create(:project)
          discipline = project.disciplines.find_by(name: equipment.class.module_parent_name) ||
               create(:discipline, name: equipment.class.module_parent_name, project: project)
          equipment.tag = create(:tag, :unique_tag, discipline: discipline)
        end
      end
    end
  end
end
