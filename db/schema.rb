# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2027_01_03_000001) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "cable_types", force: :cascade do |t|
    t.bigint "discipline_id", null: false
    t.string "code"
    t.string "spec_summary"
    t.text "notes", default: "", null: false
    t.integer "primary_role", null: false
    t.integer "construction"
    t.integer "groups"
    t.integer "conductor_material"
    t.float "csa"
    t.integer "insulation"
    t.integer "bedding"
    t.integer "armour"
    t.integer "sheath"
    t.decimal "bedding_od", precision: 3, scale: 1
    t.decimal "overall_od", precision: 3, scale: 1
    t.integer "temperature_rating"
    t.integer "voltage_rating"
    t.integer "fire_protection"
    t.jsonb "environment_protection"
    t.jsonb "applicable_standard"
    t.string "detail_type"
    t.bigint "detail_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["detail_type", "detail_id"], name: "index_cable_types_on_detail_type_and_detail_id"
    t.index ["discipline_id", "code"], name: "index_cable_types_on_discipline_id_and_code", unique: true
    t.index ["discipline_id"], name: "index_cable_types_on_discipline_id"
  end

  create_table "cables", force: :cascade do |t|
    t.decimal "route_length", precision: 4, scale: 1
    t.decimal "vertical_allowance", precision: 3, scale: 1
    t.decimal "termination_allowance", precision: 3, scale: 1
    t.integer "start_mark"
    t.integer "end_mark"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "from_type"
    t.integer "from_id"
    t.string "to_type"
    t.integer "to_id"
    t.text "notes"
    t.integer "cable_type_id", null: false
    t.index ["cable_type_id"], name: "index_cables_on_cable_type_id"
    t.index ["from_type", "from_id"], name: "index_cables_on_from"
    t.index ["to_type", "to_id"], name: "index_cables_on_to"
  end

  create_table "change_management_order_documents", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "document_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id"], name: "index_change_management_order_documents_on_document_id"
    t.index ["order_id", "document_id"], name: "index_cm_order_documents_on_order_and_document", unique: true
    t.index ["order_id"], name: "index_change_management_order_documents_on_order_id"
  end

  create_table "change_management_orders", force: :cascade do |t|
    t.text "description"
    t.bigint "proposal_id", null: false
    t.bigint "workflow_id", null: false
    t.bigint "current_stage_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "project_id", null: false
    t.index ["current_stage_id"], name: "index_change_management_orders_on_current_stage_id"
    t.index ["project_id"], name: "index_change_management_orders_on_project_id"
    t.index ["proposal_id"], name: "index_change_management_orders_on_proposal_id", unique: true
    t.index ["workflow_id"], name: "index_change_management_orders_on_workflow_id"
  end

  create_table "change_management_proposal_documents", force: :cascade do |t|
    t.bigint "proposal_id", null: false
    t.bigint "document_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["document_id"], name: "index_change_management_proposal_documents_on_document_id"
    t.index ["proposal_id", "document_id"], name: "index_cm_proposal_documents_on_proposal_and_document", unique: true
    t.index ["proposal_id"], name: "index_change_management_proposal_documents_on_proposal_id"
  end

  create_table "change_management_proposals", force: :cascade do |t|
    t.text "description"
    t.text "cost_benefit_analysis"
    t.text "risk_assessment"
    t.text "engineering_design"
    t.bigint "request_id", null: false
    t.bigint "discipline_id", null: false
    t.bigint "workflow_id", null: false
    t.bigint "current_stage_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "project_id", null: false
    t.index ["current_stage_id"], name: "index_change_management_proposals_on_current_stage_id"
    t.index ["discipline_id"], name: "index_change_management_proposals_on_discipline_id"
    t.index ["project_id"], name: "index_change_management_proposals_on_project_id"
    t.index ["request_id"], name: "index_change_management_proposals_on_request_id", unique: true
    t.index ["workflow_id"], name: "index_change_management_proposals_on_workflow_id"
  end

  create_table "change_management_requests", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.integer "serial"
    t.text "reason", null: false
    t.text "summary", null: false
    t.integer "duration", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "title", null: false
    t.bigint "workflow_id"
    t.bigint "current_stage_id"
    t.index ["current_stage_id"], name: "index_change_management_requests_on_current_stage_id"
    t.index ["project_id", "serial"], name: "index_change_management_requests_on_project_id_and_serial", unique: true
    t.index ["project_id"], name: "index_change_management_requests_on_project_id"
    t.index ["title", "project_id"], name: "index_change_management_requests_on_title_and_project_id", unique: true
    t.index ["workflow_id"], name: "index_change_management_requests_on_workflow_id"
  end

  create_table "compliance_strategies", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_compliance_strategies_on_code", unique: true
  end

  create_table "compliance_strategy_steps", force: :cascade do |t|
    t.bigint "compliance_strategy_id", null: false
    t.bigint "workflow_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "code"
    t.index ["compliance_strategy_id", "position"], name: "idx_on_compliance_strategy_id_position_14bf0d14b6", unique: true
    t.index ["compliance_strategy_id"], name: "index_compliance_strategy_steps_on_compliance_strategy_id"
    t.index ["workflow_id"], name: "index_compliance_strategy_steps_on_workflow_id"
  end

  create_table "data_snapshot_sources", force: :cascade do |t|
    t.bigint "document_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "content_model", null: false
    t.index ["document_id"], name: "index_data_snapshot_sources_on_document_id", unique: true
  end

  create_table "data_snapshots", force: :cascade do |t|
    t.bigint "transition_event_id", null: false
    t.boolean "full_snapshot", default: false, null: false
    t.jsonb "data"
    t.string "schema_version"
    t.boolean "file_unchanged", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["transition_event_id"], name: "index_data_snapshots_on_transition_event_id"
  end

  create_table "disciplines", force: :cascade do |t|
    t.string "name"
    t.bigint "project_id", null: false
    t.jsonb "prefix_schema"
    t.string "code", comment: "Short 2-3 character code for display"
    t.integer "sort_order", default: 100, comment: "Display order in UI (lower numbers first)"
    t.text "notes"
    t.bigint "swatch_id"
    t.index ["project_id", "code"], name: "index_disciplines_on_project_id_and_code", unique: true
    t.index ["project_id", "name"], name: "index_disciplines_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_disciplines_on_project_id"
    t.index ["sort_order"], name: "index_disciplines_on_sort_order"
    t.index ["swatch_id"], name: "index_disciplines_on_swatch_id"
  end

  create_table "doc_types", force: :cascade do |t|
    t.bigint "discipline_id"
    t.string "code", null: false
    t.string "name", null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "compliance_strategy_id", null: false
    t.integer "storage_type", null: false
    t.index ["compliance_strategy_id"], name: "index_doc_types_on_compliance_strategy_id"
    t.index ["discipline_id", "code"], name: "index_doc_types_on_discipline_id_and_code", unique: true
    t.index ["discipline_id"], name: "index_doc_types_on_discipline_id"
  end

  create_table "documents", force: :cascade do |t|
    t.bigint "doc_type_id"
    t.integer "serial"
    t.string "title", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "doc_number"
    t.index ["doc_number"], name: "index_documents_on_doc_number", unique: true
    t.index ["doc_type_id"], name: "index_documents_on_doc_type_id"
    t.index ["serial", "doc_type_id"], name: "index_documents_on_serial_and_doc_type_id", unique: true
  end

  create_table "electrical_cable_type_details", force: :cascade do |t|
    t.float "neutral_csa"
    t.float "earth_csa"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "electrical_circuits", force: :cascade do |t|
    t.integer "electrical_switchboard_id", null: false
    t.integer "serial"
    t.integer "phase"
    t.integer "device"
    t.integer "poles"
    t.integer "curve"
    t.float "rating"
    t.integer "elcb"
    t.boolean "contactor"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["electrical_switchboard_id", "serial"], name: "index_electrical_circuits_on_switchboard_id_and_serial", unique: true
    t.index ["electrical_switchboard_id"], name: "index_electrical_circuits_on_electrical_switchboard_id"
  end

  create_table "electrical_demands", force: :cascade do |t|
    t.integer "demandable_id", null: false
    t.integer "basis"
    t.text "basis_notes"
    t.float "supply"
    t.integer "config"
    t.float "power"
    t.float "vector"
    t.float "power_factor"
    t.float "current"
    t.float "duty"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "notes"
    t.string "demandable_type"
    t.integer "supply_reference"
    t.integer "voltage_reference"
    t.integer "frequency"
    t.index ["demandable_type", "demandable_id"], name: "index_electrical_demands_on_demandable"
  end

  create_table "electrical_equipment", force: :cascade do |t|
    t.string "equipment_type", null: false
    t.string "ingress_protection"
    t.jsonb "additional_data"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "electrical_heaters", force: :cascade do |t|
    t.integer "heater_type", null: false
    t.integer "application", null: false
    t.string "ingress_protection"
    t.float "sheath_temperature_max"
    t.float "power_density_min"
    t.float "power_density_max"
    t.integer "sheath_material"
    t.integer "insulation_material"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "notes"
  end

  create_table "electrical_light_ccts", force: :cascade do |t|
    t.integer "light_fitting_type"
    t.integer "quantity"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "notes"
  end

  create_table "electrical_motors", force: :cascade do |t|
    t.integer "motor_type"
    t.integer "frame_size"
    t.integer "poles"
    t.string "ingress_protection"
    t.float "speed_rated"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "notes"
  end

  create_table "electrical_socket_ccts", force: :cascade do |t|
    t.integer "socket_type"
    t.integer "quantity"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "notes"
  end

  create_table "electrical_switchboards", force: :cascade do |t|
    t.float "busbar_rating"
    t.float "busbar_fault_rating"
    t.float "busbar_fault_duration"
    t.string "cable_entry"
    t.text "incomer_protection"
    t.text "metering"
    t.text "neutral_bar_connections"
    t.text "earth_bar_connections"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "voltage_rating"
    t.string "ingress_protection"
    t.text "notes"
  end

  create_table "import_batches", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "project_id", null: false
    t.bigint "discipline_id"
    t.string "importer_key", null: false
    t.string "original_filename", null: false
    t.binary "file_data", null: false
    t.jsonb "column_mapping", default: {}, null: false
    t.integer "status", default: 0, null: false
    t.integer "row_count"
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "sheet_name"
    t.boolean "create_missing_tags", default: false, null: false
    t.index ["expires_at"], name: "index_import_batches_on_expires_at"
    t.index ["user_id"], name: "index_import_batches_on_user_id"
  end

  create_table "import_mapping_presets", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "importer_key", null: false
    t.jsonb "column_mapping", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "importer_key"], name: "index_import_mapping_presets_on_user_and_importer_key", unique: true
  end

  create_table "instrument_cable_type_details", force: :cascade do |t|
    t.boolean "individual_screen", default: false, null: false
    t.boolean "overall_screen", default: false, null: false
    t.float "twist_pitch"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "instrument_pressure_gauges", force: :cascade do |t|
    t.integer "measurement_type", null: false
    t.integer "pressure_unit"
    t.float "range_min", null: false
    t.float "range_max", null: false
    t.integer "fluid_phase"
    t.integer "process_fluid"
    t.integer "accuracy_class"
    t.integer "dial_size"
    t.integer "connection_type"
    t.integer "connection_size"
    t.integer "case_material"
    t.integer "wetted_material"
    t.integer "movement_type"
    t.boolean "liquid_filled"
    t.integer "fill_fluid"
    t.string "ingress_protection"
    t.boolean "safety_pattern"
    t.jsonb "accessories"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "instrument_pressure_transmitters", force: :cascade do |t|
    t.integer "measurement_type", null: false
    t.integer "pressure_unit"
    t.float "range_min", null: false
    t.float "range_max", null: false
    t.integer "signal"
    t.integer "communication"
    t.integer "fluid_phase"
    t.integer "process_fluid"
    t.integer "accuracy_class"
    t.integer "connection_type"
    t.integer "connection_size"
    t.integer "case_material"
    t.integer "wetted_material"
    t.integer "movement_type"
    t.string "ingress_protection"
    t.jsonb "accessories"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "instrument_temperature_gauges", force: :cascade do |t|
    t.integer "sensor_type", null: false
    t.integer "temperature_unit"
    t.float "range_min", null: false
    t.float "range_max", null: false
    t.integer "stem_length"
    t.integer "stem_type"
    t.integer "dial_size"
    t.integer "connection_type"
    t.integer "connection_size"
    t.integer "case_material"
    t.integer "wetted_material"
    t.string "ingress_protection"
    t.jsonb "accessories"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "issues", force: :cascade do |t|
    t.bigint "document_id", null: false
    t.string "revision_code", null: false
    t.string "reason", null: false
    t.bigint "source_format_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "compliance_strategy_step_id"
    t.bigint "current_stage_id"
    t.bigint "workflow_id"
    t.bigint "change_order_id"
    t.index ["change_order_id"], name: "index_issues_on_change_order_id"
    t.index ["compliance_strategy_step_id"], name: "index_issues_on_compliance_strategy_step_id"
    t.index ["current_stage_id"], name: "index_issues_on_current_stage_id"
    t.index ["document_id", "revision_code"], name: "index_issues_on_document_id_and_revision_code", unique: true
    t.index ["document_id"], name: "index_issues_on_document_id"
    t.index ["source_format_id"], name: "index_issues_on_source_format_id"
    t.index ["workflow_id"], name: "index_issues_on_workflow_id"
  end

  create_table "locations", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.integer "exposure"
    t.text "exposure_notes"
    t.integer "corrosivity"
    t.text "corrosivity_notes"
    t.bigint "project_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "parent_id"
    t.index ["parent_id"], name: "index_locations_on_parent_id"
    t.index ["project_id", "name"], name: "index_locations_on_project_id_and_name", unique: true
    t.index ["project_id"], name: "index_locations_on_project_id"
  end

  create_table "projects", force: :cascade do |t|
    t.string "code"
    t.string "title"
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "swatch_id"
    t.integer "frequency"
    t.string "label_separator", null: false
    t.string "tag_prefix_separator", null: false
    t.string "tag_suffix_separator", null: false
    t.integer "tag_serial_digits", null: false
    t.index ["swatch_id"], name: "index_projects_on_swatch_id"
  end

  create_table "roles", force: :cascade do |t|
    t.string "name"
    t.string "resource_type"
    t.integer "resource_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name", "resource_type", "resource_id"], name: "index_roles_on_name_and_resource_type_and_resource_id"
    t.index ["name"], name: "index_roles_on_name"
    t.index ["resource_type", "resource_id"], name: "index_roles_on_resource"
  end

  create_table "source_formats", force: :cascade do |t|
    t.string "title", null: false
    t.string "file_extension"
    t.string "revision"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "vendor"
    t.index ["revision", "title"], name: "index_source_formats_on_revision_and_title", unique: true
  end

  create_table "swatches", force: :cascade do |t|
    t.string "name", null: false
    t.string "bg", null: false
    t.string "text", null: false
    t.string "form_bg", null: false
    t.string "form_field", null: false
    t.string "card_bg", null: false
    t.string "card_header_bg", null: false
    t.string "card_border", null: false
    t.string "badge_bg", null: false
    t.string "badge_text", null: false
    t.string "link_text", null: false
    t.string "link_hover", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_swatches_on_name", unique: true
  end

  create_table "tags", force: :cascade do |t|
    t.integer "discipline_id", null: false
    t.string "prefix"
    t.integer "serial"
    t.string "suffix", default: ""
    t.string "service"
    t.text "notes"
    t.integer "stage"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "tagable_type"
    t.integer "tagable_id"
    t.bigint "parent_id"
    t.bigint "location_id"
    t.virtual "full_tag", type: :string, as: "(((COALESCE(prefix, ''::character varying))::text || lpad((serial)::text, 6, '0'::text)) || (COALESCE(suffix, ''::character varying))::text)", stored: true
    t.virtual "loop_id", type: :string, as: "(upper(\"left\"((COALESCE(prefix, ''::character varying))::text, 1)) || lpad((serial)::text, 6, '0'::text))", stored: true
    t.index ["discipline_id", "full_tag"], name: "index_tags_on_discipline_and_full_tag", unique: true
    t.index ["discipline_id"], name: "index_tags_on_discipline_id"
    t.index ["location_id"], name: "index_tags_on_location_id"
    t.index ["loop_id"], name: "index_tags_on_loop_id"
    t.index ["parent_id"], name: "index_tags_on_parent_id"
    t.index ["tagable_type", "tagable_id"], name: "index_tags_on_tagable"
    t.index ["tagable_type", "tagable_id"], name: "index_tags_on_tagable_unique", unique: true, where: "(tagable_id IS NOT NULL)"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "job_title"
    t.string "time_zone", default: "UTC", null: false
    t.string "preferred_locale"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  create_table "users_roles", id: false, force: :cascade do |t|
    t.integer "user_id"
    t.integer "role_id"
    t.index ["role_id"], name: "index_users_roles_on_role_id"
    t.index ["user_id", "role_id"], name: "index_users_roles_on_user_id_and_role_id"
    t.index ["user_id"], name: "index_users_roles_on_user_id"
  end

  create_table "versions", force: :cascade do |t|
    t.bigint "whodunnit"
    t.datetime "created_at"
    t.bigint "item_id", null: false
    t.string "item_type", null: false
    t.string "event", null: false
    t.jsonb "object"
    t.bigint "current_project_id"
    t.string "ip"
    t.string "user_agent"
    t.index ["current_project_id"], name: "index_versions_on_current_project_id"
    t.index ["item_type", "item_id"], name: "index_versions_on_item_type_and_item_id"
  end

  create_table "workflow_stages", force: :cascade do |t|
    t.bigint "workflow_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.boolean "initial", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "required_role"
    t.string "discipline_code"
    t.string "code"
    t.string "required_role_scope", default: "discipline", null: false
    t.index ["workflow_id"], name: "index_workflow_stages_on_workflow_id"
  end

  create_table "workflow_transition_events", force: :cascade do |t|
    t.bigint "transition_id", null: false
    t.string "issuable_type", null: false
    t.bigint "issuable_id", null: false
    t.bigint "user_id", null: false
    t.text "comment"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["issuable_type", "issuable_id"], name: "index_workflow_transition_events_on_issuable"
    t.index ["transition_id"], name: "index_workflow_transition_events_on_transition_id"
    t.index ["user_id"], name: "index_workflow_transition_events_on_user_id"
  end

  create_table "workflow_transitions", force: :cascade do |t|
    t.bigint "from_stage_id", null: false
    t.bigint "to_stage_id", null: false
    t.string "name", null: false
    t.boolean "comment_required", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "code"
    t.index ["from_stage_id"], name: "index_workflow_transitions_on_from_stage_id"
    t.index ["to_stage_id"], name: "index_workflow_transitions_on_to_stage_id"
  end

  create_table "workflows", force: :cascade do |t|
    t.bigint "project_id"
    t.string "name", null: false
    t.string "code", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "cloned_from_id"
    t.string "variant_reason"
    t.index ["cloned_from_id"], name: "index_workflows_on_cloned_from_id"
    t.index ["code"], name: "index_workflows_on_code_when_global", unique: true, where: "(project_id IS NULL)"
    t.index ["project_id", "code"], name: "index_workflows_on_project_id_and_code", unique: true
    t.index ["project_id"], name: "index_workflows_on_project_id"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "cable_types", "disciplines"
  add_foreign_key "cables", "cable_types"
  add_foreign_key "change_management_order_documents", "change_management_orders", column: "order_id"
  add_foreign_key "change_management_order_documents", "documents"
  add_foreign_key "change_management_orders", "change_management_proposals", column: "proposal_id"
  add_foreign_key "change_management_orders", "projects"
  add_foreign_key "change_management_orders", "workflow_stages", column: "current_stage_id"
  add_foreign_key "change_management_orders", "workflows"
  add_foreign_key "change_management_proposal_documents", "change_management_proposals", column: "proposal_id"
  add_foreign_key "change_management_proposal_documents", "documents"
  add_foreign_key "change_management_proposals", "change_management_requests", column: "request_id"
  add_foreign_key "change_management_proposals", "disciplines"
  add_foreign_key "change_management_proposals", "projects"
  add_foreign_key "change_management_proposals", "workflow_stages", column: "current_stage_id"
  add_foreign_key "change_management_proposals", "workflows"
  add_foreign_key "change_management_requests", "workflow_stages", column: "current_stage_id"
  add_foreign_key "change_management_requests", "workflows"
  add_foreign_key "compliance_strategy_steps", "compliance_strategies"
  add_foreign_key "compliance_strategy_steps", "workflows"
  add_foreign_key "data_snapshot_sources", "documents"
  add_foreign_key "data_snapshots", "workflow_transition_events", column: "transition_event_id"
  add_foreign_key "disciplines", "projects"
  add_foreign_key "disciplines", "swatches"
  add_foreign_key "doc_types", "compliance_strategies"
  add_foreign_key "doc_types", "disciplines"
  add_foreign_key "documents", "doc_types"
  add_foreign_key "electrical_circuits", "electrical_switchboards"
  add_foreign_key "import_batches", "disciplines"
  add_foreign_key "import_batches", "projects"
  add_foreign_key "issues", "change_management_orders", column: "change_order_id"
  add_foreign_key "issues", "compliance_strategy_steps"
  add_foreign_key "issues", "source_formats"
  add_foreign_key "issues", "workflow_stages", column: "current_stage_id"
  add_foreign_key "issues", "workflows"
  add_foreign_key "locations", "locations", column: "parent_id"
  add_foreign_key "locations", "projects"
  add_foreign_key "projects", "swatches"
  add_foreign_key "tags", "disciplines"
  add_foreign_key "tags", "locations"
  add_foreign_key "tags", "tags", column: "parent_id"
  add_foreign_key "workflow_stages", "workflows"
  add_foreign_key "workflow_transition_events", "users"
  add_foreign_key "workflow_transition_events", "workflow_transitions", column: "transition_id"
  add_foreign_key "workflow_transitions", "workflow_stages", column: "from_stage_id"
  add_foreign_key "workflow_transitions", "workflow_stages", column: "to_stage_id"
  add_foreign_key "workflows", "projects"
  add_foreign_key "workflows", "workflows", column: "cloned_from_id"
end
