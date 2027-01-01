# frozen_string_literal: true
require "test_helper"
require Rails.root.join("lib", "generators", "project_assistant", "scaffold_generator").to_s
require Rails.root.join("lib", "generators", "project_assistant", "add_field_generator").to_s
require Rails.root.join("lib", "generators", "project_assistant", "remove_field_generator").to_s

module ProjectAssistant
  class AddFieldGeneratorTest < Rails::Generators::TestCase
    tests ProjectAssistant::AddFieldGenerator
    destination Rails.root.join("tmp", "generators", "add_field")
    setup :prepare_destination

    TABLE_NAME = "add_field_test_gizmos"
    CLASS_NAME = "AddFieldTestGizmo"

    setup do
      # Same sandbox-fixture approach as remove_field_generator_test.rb -
      # realistic text for every non-model-discovery touchpoint comes from
      # actually running ScaffoldGenerator, since discover/validate here
      # never reads this text for the field itself (it reflects on a real,
      # live model class - see build_live_table_and_model).
      FileUtils.mkdir_p(File.join(destination_root, "config", "constants"))
      FileUtils.mkdir_p(File.join(destination_root, "config", "locales", "core", "en"))
      %w[km th cn].each { |l| FileUtils.mkdir_p(File.join(destination_root, "config", "locales", "core", l)) }

      File.write(File.join(destination_root, "config", "routes.rb"), <<~RUBY)
        Rails.application.routes.draw do
          resources :#{TABLE_NAME}
          # Insertion point for non-nested routes
        end
      RUBY
      File.write(File.join(destination_root, "config", "constants", "core.yml"), "nr: \"Not Required\"\n")
      File.write(File.join(destination_root, "config", "constants", "shared_enums.yml"),
        "shared_enums:\n  existing_shared:\n    foo: 0\n    bar: 1\n")
      %w[en km th cn].each do |locale|
        # Genuine top-level attributes: key (sibling of activerecord:),
        # required by ScaffoldHelper#shared_label_defined?/
        # #insert_shared_label_translations - without it, the bare
        # "attributes:" match would land on the nested
        # activerecord.attributes: key instead.
        File.write(File.join(destination_root, "config", "locales", "core", locale, "#{locale}.models.yml"),
          "#{locale}:\n  attributes:\n  activerecord:\n    models:\n    attributes:\n      enums:\n        existing_shared:\n          foo: \"Foo\"\n          bar: \"Bar\"\n")
        File.write(File.join(destination_root, "config", "locales", "core", locale, "#{locale}.views.yml"), "#{locale}:\n")
      end
      File.write(File.join(destination_root, "config", "application.rb"), <<~RUBY)
        module TestApp
          class Application < Rails::Application
          end
        end
      RUBY

      capture(:stdout) do
        ScaffoldGenerator.start(
          [CLASS_NAME,
           "existing_field:string:required=true",
           "existing_unique:string:unique=true",
           "existing_status:enum:keys=active,retired",
           "existing_owner:references",
           "--nesting=none"],
          destination_root: destination_root
        )
      end

      build_live_table_and_model
    end

    teardown do
      drop_live_table_and_model
    end

    # --- Golden path, one per field category ---

    test "adds a plain required attribute to every touchpoint" do
      run_add_field("new_field:string:required:valid=widget")
      assert_added_to_model(/validates :new_field, presence: true\n/)
      assert_added_to_model(/:new_field\b/) # ransackable_attributes
      assert_added_to_controller(/:new_field\b/)
      assert_added_to_views("new_field")
      assert_added_to_factory(/new_field \{ "widget" \}\n/)
      assert_added_to_model_test(/test_required_fields\(.*?:new_field.*?\)/)
      assert_added_to_system_test(/\bnew_field\b/)

      # Surgical, not a wipe: existing fields must survive untouched.
      assert_match(/:existing_unique\b/, model_content)
      assert_match(/validates :existing_unique, uniqueness: true/, model_content)

      migration = migration_content(:new_field)
      assert_match(/add_column :#{TABLE_NAME}, :new_field, :string/, migration)
      assert_match(/UPDATE #{TABLE_NAME} SET new_field = 'widget' WHERE new_field IS NULL/, migration)
      assert_match(/change_column_null :#{TABLE_NAME}, :new_field, false/, migration)
      assert_match(/def up/, migration) # not `change` - execute+change_column_null isn't reversible as one block
    end

    test "adds a unique attribute to every touchpoint" do
      run_add_field("new_unique:string:unique")
      assert_added_to_model(/validates :new_unique, uniqueness: true\n/)
      assert_added_to_model_test(/test_unique_fields\(.*?:new_unique.*?\)/)
      assert_match(/validates :existing_field, presence: true/, model_content)

      migration = migration_content(:new_unique)
      assert_match(/add_column :#{TABLE_NAME}, :new_unique, :string/, migration)
      assert_match(/add_index :#{TABLE_NAME}, \[:new_unique\], unique: true/, migration)
      assert_match(/def change/, migration) # no backfill needed - plain `change` is fine
    end

    test "adds a scoped unique attribute (issue #27) to every touchpoint" do
      run_add_field("new_code:string:unique=existing_owner")
      assert_added_to_model(/validates :new_code, uniqueness: \{ scope: :existing_owner_id \}\n/)
      assert_added_to_model_test(/test_unique_fields\(.*?new_code: \[:existing_owner\].*?\)/)

      migration = migration_content(:new_code)
      assert_match(/add_column :#{TABLE_NAME}, :new_code, :string/, migration)
      assert_match(/add_index :#{TABLE_NAME}, \[:existing_owner_id, :new_code\], unique: true/, migration)
    end

    test "aborts when a unique scope isn't a real association on the existing model" do
      assert_raises(Thor::Error) { run_add_field("new_code:string:unique=not_a_real_association") }
    end

    test "adds an enum field, including its constants and locale sub-blocks" do
      run_add_field("new_status:enum:keys=on,off")
      assert_added_to_model(/enum :new_status, Constants\..*?\.to_h.*?\n/)
      assert_added_to_model_test(/test_enum_field\(:new_status, prefix: true\)/)
      assert_match(/new_status:\n(\s+(on|off): \d\n)+/, constants_content)
      assert_match(/existing_status:\n(\s+(active|retired): \d\n)+/, constants_content) # sibling survives
      assert_match(/new_status: "New status"/i, locale_content("en"))
      index_content = File.read(File.join(destination_root, "app", "views", TABLE_NAME, "index.html.erb"))
      assert_match(/^[ \t]*<%= enum_search_select\(f, \w+, :new_status\) %>\n[ \t]*<%= search_button\(f\) %>/, index_content)
      refute_match(/:new_status_cont\b/, index_content)
    end

    test "adds an enum_translated field, including the sibling pluralized locale block" do
      run_add_field("new_status_t:enum_translated:keys=red,blue")
      assert_added_to_model(/enum :new_status_t, Constants\..*?\.to_h.*?\n/)
      assert_added_to_model_test(/test_enum_translations\(.*?:new_status_t.*?\)/)
      locale = locale_content("en")
      assert_match(/new_status_t: "New status t"/i, locale)
      assert_match(/new_status_ts:\n(\s+(red|blue): "(Red|Blue)"\n)+/i, locale)
    end

    test "an enum_translated field's views are told to translate it, not just that it's an enum" do
      # @classification_type collapses :enum_translated down to :enum for
      # the column/validation/factory touchpoints (correctly - the DB and
      # validations don't care), but the view helpers themselves branch on
      # :enum vs :enum_translated to decide whether to render a
      # translated label or the raw key. Reusing that same collapsed
      # value for the views' own `type:` kwarg silently dropped the
      # translation for every enum_translated field added this way.
      run_add_field("new_status_t:enum_translated:keys=red,blue")
      %w[_form.html.erb show.html.erb _card.html.erb _row.html.erb].each do |view|
        content = File.read(File.join(destination_root, "app", "views", TABLE_NAME, view))
        assert_match(/:new_status_t.*?type: :enum_translated/, content,
          "expected #{view} to render new_status_t with type: :enum_translated, not :enum")
      end
    end

    test "adds an enum field reusing an existing shared enum - issue #21" do
      # :shared is a boolean, not an alias - reusing an existing shared enum
      # means naming the field after it, not inventing a different name.
      run_add_field("existing_shared:enum:shared")
      assert_added_to_model(/enum :existing_shared, Constants\.shared_enums\.existing_shared\.to_h, prefix: true\n/)
      # Nothing new under Constants.shared_enums.existing_shared itself - it
      # already has everything this field needs. assert_equal, not just a
      # presence match, so a stray duplicate "existing_shared:" block
      # (inserted alongside the original rather than reusing it) fails
      # loudly instead of slipping past a loose substring check.
      assert_equal 1, shared_enums_content.scan(/^\s+existing_shared:\n/).size
      assert_match(/existing_shared:\n\s+foo: 0\n\s+bar: 1\n/, shared_enums_content)
      refute_match(/existing_shared/, constants_content)
      # The field's own label is still added here, but not an enum-values
      # block - those translations already exist under
      # activerecord.attributes.enums.existing_shared.
      locale = locale_content("en")
      assert_match(/existing_shared: "Existing shared"/i, locale)
      refute_match(/existing_shareds:/, locale)
    end

    test "defines a new shared enum the first time it's used - issue #21" do
      run_add_field("brand_new_shared:enum_translated:shared:keys=alpha,beta")
      assert_added_to_model(/enum :brand_new_shared, Constants\.shared_enums\.brand_new_shared\.to_h, prefix: true\n/)
      assert_added_to_model_test(/test_enum_field\(:brand_new_shared, prefix: true, constants_path: "shared_enums\.brand_new_shared"\)/)
      # Defined under the top-level shared_enums: key, not this model's own -
      # exactly once, not duplicated into both places.
      assert_match(/shared_enums:\n(.*\n)*?\s+brand_new_shared:\n\s+alpha: 0\n\s+beta: 1\n/, shared_enums_content)
      assert_equal 1, shared_enums_content.scan(/^\s+brand_new_shared:\n/).size
      refute_match(/brand_new_shared/, constants_content)
      locale = locale_content("en")
      assert_match(/brand_new_shared: "Brand new shared"/i, locale)
      assert_match(/brand_new_shared:\n\s+alpha: "Alpha"\n\s+beta: "Beta"\n/, locale)
    end

    test "accepts shared on a field type other than enum/enum_translated" do
      # :shared is valid for any type (see ScaffoldHelper#shared_label?) -
      # for a non-enum field it only means the label, written to the
      # core locale file's top-level attributes: key instead of a
      # per-model one.
      run_add_field("new_label:string:shared")
      assert_added_to_model(/"new_label"/) # ransackable_attributes

      core_content = locale_content("en")
      assert_match(/^  attributes:\n\s+new_label: "New label"/, core_content)
      refute_match(/add_field_test_gizmo:\n\s+new_label:/i, core_content) # not a per-model entry
    end

    test "reuses an existing shared label instead of redefining it" do
      %w[en km th cn].each do |locale|
        locale_file = File.join(destination_root, "config", "locales", "core", locale, "#{locale}.models.yml")
        File.write(locale_file, File.read(locale_file).sub("  attributes:\n", "  attributes:\n    new_label: \"New label\"\n"))
      end

      run_add_field("new_label:string:shared")

      assert_equal 1, locale_content("en").scan(/new_label: "New label"/).size
    end

    test "rejects a non-boolean shared value" do
      assert_raises(Thor::Error) { run_add_field("new_level:enum:shared=maybe") }
    end

    test "rejects the label option" do
      assert_raises(Thor::Error) { run_add_field("new_name:string:label") }
    end

    test "adds an optional reference field, including the migration's add_reference" do
      run_add_field("new_owner:references")
      assert_added_to_model(/belongs_to :new_owner, optional: true\n/)
      assert_added_to_model(/"new_owner"\]/) # ransackable_associations
      assert_added_to_controller(/:new_owner_id\b/)
      assert_added_to_controller(/@new_owners = policy_scope\(NewOwner\)/)
      assert_added_to_system_test(/@index_fields = %i\[[^\]]*\bnew_owner\b/)
      assert_match(/add_field_test_gizmo: \{[^}]*new_owner_id: nil[^}]*\} \}/m, controller_test_content)
      migration = migration_content(:new_owner)
      assert_match(/add_reference :#{TABLE_NAME}, :new_owner, null: true, foreign_key: true/, migration)
      refute_match(/change_column_null/, migration) # references never get a DB-level NOT NULL here
    end

    test "adds a required reference field without needing valid: - references never get a DB constraint" do
      run_add_field("new_owner_req:references:required")
      assert_added_to_model(/belongs_to :new_owner_req\n/) # no `, optional: true` - required
      migration = migration_content(:new_owner_req)
      assert_match(/add_reference :#{TABLE_NAME}, :new_owner_req, null: true, foreign_key: true/, migration)
      refute_match(/change_column_null/, migration)
    end

    test "adds a unique reference field with a unique index on its foreign key" do
      run_add_field("new_owner:references:unique")
      assert_added_to_model(/validates :new_owner, uniqueness: true\n/)
      assert_added_to_model_test(/test_unique_fields\(.*?:new_owner.*?\)/)
      migration = migration_content(:new_owner)
      assert_match(/add_reference :#{TABLE_NAME}, :new_owner, null: true, foreign_key: true, index: \{ unique: true \}/, migration)
      refute_match(/add_index/, migration)
    end

    test "adds a scoped unique reference field with a composite unique index on the foreign keys" do
      run_add_field("new_owner:references:unique=existing_owner")
      assert_added_to_model(/validates :new_owner, uniqueness: \{ scope: :existing_owner_id \}\n/)
      assert_added_to_model_test(/test_unique_fields\(.*?new_owner: \[:existing_owner\].*?\)/)
      migration = migration_content(:new_owner)
      assert_match(/add_reference :#{TABLE_NAME}, :new_owner, null: true, foreign_key: true\n/, migration)
      assert_match(/add_index :#{TABLE_NAME}, \[:existing_owner_id, :new_owner_id\], unique: true/, migration)
    end

    test "adds a polymorphic reference field with type and id columns, and no select, factory owner or sort link" do
      run_add_field("subject:references:polymorphic")
      assert_added_to_model(/belongs_to :subject, polymorphic: true, optional: true\n/)
      refute_match(/"subject"/, model_content) # not in ransackable_associations
      refute_match(/:subject_(?:type|id)\b/, controller_content) # not permitted
      refute_match(/policy_scope\(Subject\)/, controller_content)
      refute_match(/subject/, controller_test_content)
      refute_match(/subject/, view_content("_form.html.erb"))
      assert_includes view_content("_header.html.erb"),
        "<th scope=\"col\"><%= #{CLASS_NAME}.human_attribute_name(:subject) %></th>"
      assert_match(/index_attribute\(row, :subject, type: :association\)/, view_content("_row.html.erb"))
      assert_match(/show_association\(@add_field_test_gizmo, :subject\)/, view_content("show.html.erb"))
      refute_match(/subject/, File.read(File.join(destination_root, "test", "factories", "#{TABLE_NAME}.rb")))
      assert_added_to_system_test(/@show_associations = %i\[.*subject.*\]/)
      assert_added_to_system_test(/@index_fields = %i\[[^\]]*\bsubject\b/)
      refute_match(/subject: nil/, File.read(File.join(destination_root, "test", "system", "#{TABLE_NAME}_system_test.rb")))
      migration = migration_content(:subject)
      assert_match(/add_reference :#{TABLE_NAME}, :subject, null: true, polymorphic: true, index: true/, migration)
    end

    test "leaves a polymorphic reference out of IMPORTABLE_ATTRIBUTES" do
      model_path = File.join(destination_root, "app", "models", "add_field_test_gizmo.rb")
      File.write(model_path, File.read(model_path).sub(
        "class AddFieldTestGizmo < ApplicationRecord\n",
        "class AddFieldTestGizmo < ApplicationRecord\n  IMPORTABLE_ATTRIBUTES = %i[existing_field].freeze\n"
      ))
      Object.const_get(CLASS_NAME).const_set(:IMPORTABLE_ATTRIBUTES, %i[existing_field].freeze)

      run_add_field("subject:references:polymorphic")
      assert_match(/IMPORTABLE_ATTRIBUTES = %i\[existing_field\]/, model_content)
    end

    test "adds a field to IMPORTABLE_ATTRIBUTES instead of the controller permit list, when present" do
      model_path = File.join(destination_root, "app", "models", "add_field_test_gizmo.rb")
      model_content_before = File.read(model_path)
      File.write(model_path, model_content_before.sub(
        "class AddFieldTestGizmo < ApplicationRecord\n",
        "class AddFieldTestGizmo < ApplicationRecord\n  IMPORTABLE_ATTRIBUTES = %i[existing_field existing_unique existing_status existing_owner_id].freeze\n"
      ))

      controller_path = File.join(destination_root, "app", "controllers", "#{TABLE_NAME}_controller.rb")
      controller_content_before = File.read(controller_path)
      File.write(controller_path, controller_content_before.sub(
        /def resource_params\s*\n\s*params\.require\(:add_field_test_gizmo\)\s*\n\s*\.permit\(.*?\)\s*\n\s*end/m,
        "def resource_params\n        params.require(:add_field_test_gizmo).permit(*AddFieldTestGizmo::IMPORTABLE_ATTRIBUTES)\n      end"
      ))
      refute_equal controller_content_before, File.read(controller_path), "the controller fixture rewrite didn't match"

      Object.const_get(CLASS_NAME).const_set(:IMPORTABLE_ATTRIBUTES, %i[existing_field existing_unique existing_status existing_owner_id].freeze)

      output = capture(:stdout) { run_add_field("new_field:string") }
      assert_match(/found\s+model_importable_attributes/, output)
      refute_match(/controller_permit/, output) # not even attempted - nothing to check there

      assert_match(/IMPORTABLE_ATTRIBUTES = %i\[existing_field existing_unique existing_status existing_owner_id new_field\]/, model_content)
      refute_match(/new_field/, controller_content)
    end

    # --- Precondition / abort tests ---

    test "aborts when the field already exists as a column" do
      assert_raises(Thor::Error) { run_add_field("existing_field:string") }
    end

    test "aborts when the field already exists as an association" do
      assert_raises(Thor::Error) { run_add_field("existing_owner:references") }
    end

    test "aborts on a nested module name" do
      generator = AddFieldGenerator.new(["ExistingModule::SubModule::Gizmo", "new_field:string"], {},
        destination_root: destination_root)
      output = capture(:stdout) do
        assert_raises(Thor::Error) { generator.invoke_all }
      end
      assert_match(/modules can't be nested/, output)
    end

    test "aborts on an invalid field spec" do
      assert_raises(Thor::Error) { run_add_field("new_field:not_a_real_type") }
    end

    test "aborts when required is given without valid for an attribute field" do
      snapshot = snapshot_all_files
      assert_raises(Thor::Error) { run_add_field("new_field:string:required") }
      assert_equal snapshot, snapshot_all_files, "the hard precondition must leave every file byte-for-byte unchanged"
    end

    test "aborts and changes nothing when a polymorphic field is required" do
      snapshot = snapshot_all_files
      output = capture(:stdout) do
        assert_raises(Thor::Error) { run_add_field("subject:references:polymorphic:required") }
      end
      assert_match(/polymorphic can't be combined with valid, unique or required/, output)
      assert_equal snapshot, snapshot_all_files
    end

    test "aborts when a polymorphic field is given a valid or unique option" do
      %w[subject:references:polymorphic:valid=1 subject:references:polymorphic:unique].each do |spec|
        output = capture(:stdout) do
          assert_raises(Thor::Error) { run_add_field(spec) }
        end
        assert_match(/polymorphic can't be combined with valid or unique/, output)
      end
    end

    test "aborts and changes nothing when a touchpoint was hand-edited since generation" do
      model_path = File.join(destination_root, "app", "models", "add_field_test_gizmo.rb")
      original = File.read(model_path)
      hand_edited = original.sub(
        "def self.ransackable_attributes(auth_object = nil)\n      [\"existing_field\", \"existing_unique\", \"existing_status\", \"created_at\", \"updated_at\"]\n    end",
        "def self.ransackable_attributes(auth_object = nil)\n      %w[existing_field existing_unique existing_status created_at updated_at]\n    end"
      )
      refute_equal original, hand_edited, "the sub! didn't actually match - fixture text drifted"
      File.write(model_path, hand_edited)

      snapshot = snapshot_all_files

      assert_raises(Thor::Error) { run_add_field("new_field:string") }

      assert_equal snapshot, snapshot_all_files, "aborting must leave every file byte-for-byte unchanged"
    end

    test "--force inserts everywhere matchable and skips just what wasn't, leaving it untouched" do
      model_path = File.join(destination_root, "app", "models", "add_field_test_gizmo.rb")
      original = File.read(model_path)
      hand_edited = original.sub(
        "def self.ransackable_attributes(auth_object = nil)\n      [\"existing_field\", \"existing_unique\", \"existing_status\", \"created_at\", \"updated_at\"]\n    end",
        "def self.ransackable_attributes(auth_object = nil)\n      %w[existing_field existing_unique existing_status created_at updated_at]\n    end"
      )
      File.write(model_path, hand_edited)

      output = capture(:stdout) { run_add_field("new_field:string", force: true) }
      assert_match(/warn.*could not be located/i, output)

      # The hand-edited ransackable_attributes line survives untouched...
      assert_match(/%w\[existing_field existing_unique existing_status created_at updated_at\]/, model_content)
      # ...but every other touchpoint for new_field was still added.
      assert_match(/:new_field\b/, controller_content)
    end

    test "finds the header's links column when its th has other attributes" do
      path = File.join(destination_root, "app", "views", TABLE_NAME, "_header.html.erb")
      original = File.read(path)
      File.write(path, original.sub('<th scope="col" width="150px">', '<th class="text-end" scope="col" width="150px">'))
      refute_equal original, File.read(path), "the header fixture rewrite didn't match"

      run_add_field("new_field:string")

      assert_match(/<th scope="col"><%= sort_link\(@q, :new_field\) %><\/th>\n  <th class="text-end" scope="col" width="150px">/, File.read(path))
    end

    test "adds the row cell before the links cell when an earlier cell spans several lines" do
      path = File.join(destination_root, "app", "views", TABLE_NAME, "_row.html.erb")
      original = File.read(path)
      File.write(path, original.sub(
        "  <td><%= index_attribute(row, :existing_field) %></td>\n",
        "  <td>\n    <span><%= row.existing_field %></span>\n  </td>\n"
      ))
      refute_equal original, File.read(path), "the row fixture rewrite didn't match"

      run_add_field("new_field:string")

      content = File.read(path)
      assert_match(/<\/span>\n  <\/td>\n/, content)
      assert_match(/index_attribute\(row, :new_field\) %><\/td>\n  <td>\n\s*<% if policy\(row\)\.show\? %>/, content)
    end

    test "adds the controller test param inside a create_params hash nested under the resource key" do
      run_add_field("new_field:string:valid=widget")

      assert_match(/add_field_test_gizmo: \{[^}]*new_field: "widget"[^}]*\} \}\s*end/m, controller_test_content)
    end

    test "adds the permit token before a trailing keyword hash in the permit list" do
      path = File.join(destination_root, "app", "controllers", "#{TABLE_NAME}_controller.rb")
      original = File.read(path)
      File.write(path, original.sub(/\.permit\((.*?)\)/m) { ".permit(#{$1}, tags: [])" })
      refute_equal original, File.read(path), "the permit fixture rewrite didn't match"

      run_add_field("new_field:string")

      assert_match(/:new_field, tags: \[\]\)/, controller_content)
    end

    test "adds the controller test param to a flat create_params hash" do
      path = File.join(destination_root, "test", "controllers", "#{TABLE_NAME}_controller_test.rb")
      original = File.read(path)
      File.write(path, original.sub(/def create_params\s*\{ \w+: \{(.*?)\} \}\s*end/m) { "def create_params\n        {#{$1}}\n      end" })
      refute_equal original, File.read(path), "the create_params fixture rewrite didn't match"

      run_add_field("new_field:string:valid=widget")

      assert_match(/def create_params\s*\{[^{}]*new_field: "widget"[^{}]*\}\s*end/m, File.read(path))
    end

    test "reports every touchpoint, found or not, even on a clean run" do
      output = capture(:stdout) { run_add_field("new_field:string") }
      assert_match(/found/i, output)
    end

    # --- Round-trip invariant: add_field and remove_field must cancel out ---

    test "adding a field then removing it restores every file to its original content" do
      snapshot_before = snapshot_all_files

      run_add_field("new_field:string:unique")

      # remove_field's own discovery reflects on the live class, not text -
      # apply the migration's effect to the live table/model directly so it
      # sees exactly what the migration claims to have created, the same
      # way build_live_table_and_model sets up the base fixture.
      ActiveRecord::Base.connection.add_column(TABLE_NAME, :new_field, :string)
      ActiveRecord::Base.connection.add_index(TABLE_NAME, :new_field, unique: true)
      Object.const_get(CLASS_NAME).reset_column_information
      Object.const_get(CLASS_NAME).validates(:new_field, uniqueness: true)

      RemoveFieldGenerator.new([CLASS_NAME, "new_field"], {}, destination_root: destination_root).invoke_all

      snapshot_after = snapshot_all_files
      # Both steps create their own new, non-cancelling timestamped
      # migration file - excluded deliberately, not silently ignored.
      migrate_glob = File.join(destination_root, "db", "migrate", "*")
      snapshot_before_sans_migrations = snapshot_before.reject { |f, _| File.fnmatch?(migrate_glob, f) }
      snapshot_after_sans_migrations = snapshot_after.reject { |f, _| File.fnmatch?(migrate_glob, f) }

      assert_equal snapshot_before_sans_migrations, snapshot_after_sans_migrations
    end

    test "adding a unique reference field then removing it restores every file to its original content" do
      snapshot_before = snapshot_all_files

      run_add_field("new_owner:references:unique")

      ActiveRecord::Base.connection.add_reference(TABLE_NAME, :new_owner, index: { unique: true })
      Object.const_get(CLASS_NAME).reset_column_information
      Object.const_get(CLASS_NAME).belongs_to(:new_owner, class_name: "User", optional: true)
      Object.const_get(CLASS_NAME).validates(:new_owner, uniqueness: true)

      RemoveFieldGenerator.new([CLASS_NAME, "new_owner"], {}, destination_root: destination_root).invoke_all

      migrate_glob = File.join(destination_root, "db", "migrate", "*")
      assert_equal snapshot_before.reject { |f, _| File.fnmatch?(migrate_glob, f) },
        snapshot_all_files.reject { |f, _| File.fnmatch?(migrate_glob, f) }
      removal = Dir.glob(File.join(destination_root, "db", "migrate", "*_remove_new_owner_from_#{TABLE_NAME}.rb")).first
      assert_match(/remove_reference :#{TABLE_NAME}, :new_owner, foreign_key: true, index: \{ unique: true \}/, File.read(removal))
    end

    test "adding a scoped unique reference field then removing it restores every file to its original content" do
      snapshot_before = snapshot_all_files

      run_add_field("new_owner:references:unique=existing_owner")

      ActiveRecord::Base.connection.add_reference(TABLE_NAME, :new_owner)
      ActiveRecord::Base.connection.add_index(TABLE_NAME, [:existing_owner_id, :new_owner_id], unique: true)
      Object.const_get(CLASS_NAME).reset_column_information
      Object.const_get(CLASS_NAME).belongs_to(:new_owner, class_name: "User", optional: true)
      Object.const_get(CLASS_NAME).validates(:new_owner, uniqueness: { scope: :existing_owner_id })

      RemoveFieldGenerator.new([CLASS_NAME, "new_owner"], {}, destination_root: destination_root).invoke_all

      migrate_glob = File.join(destination_root, "db", "migrate", "*")
      assert_equal snapshot_before.reject { |f, _| File.fnmatch?(migrate_glob, f) },
        snapshot_all_files.reject { |f, _| File.fnmatch?(migrate_glob, f) }
      removal = File.read(Dir.glob(File.join(destination_root, "db", "migrate", "*_remove_new_owner_from_#{TABLE_NAME}.rb")).first)
      assert_match(/remove_index :#{TABLE_NAME}, \[:existing_owner_id, :new_owner_id\]/, removal)
      assert_match(/remove_reference :#{TABLE_NAME}, :new_owner, foreign_key: true\n/, removal)
    end

    test "adding a polymorphic field then removing it restores every file to its original content" do
      snapshot_before = snapshot_all_files

      run_add_field("subject:references:polymorphic")

      ActiveRecord::Base.connection.add_reference(TABLE_NAME, :subject, polymorphic: true, index: true)
      Object.const_get(CLASS_NAME).reset_column_information
      Object.const_get(CLASS_NAME).belongs_to(:subject, polymorphic: true, optional: true)

      RemoveFieldGenerator.new([CLASS_NAME, "subject"], {}, destination_root: destination_root).invoke_all

      migrate_glob = File.join(destination_root, "db", "migrate", "*")
      assert_equal snapshot_before.reject { |f, _| File.fnmatch?(migrate_glob, f) },
        snapshot_all_files.reject { |f, _| File.fnmatch?(migrate_glob, f) }
    end

    private

      # .start catches Thor::Error and exits cleanly (the right behavior
      # for the real CLI) - .new(...).invoke_all is the lower-level API
      # that actually propagates it, needed for testing abort paths (same
      # pattern remove_field_generator_test.rb already uses).
      def run_add_field(field_spec, force: false)
        AddFieldGenerator.new([CLASS_NAME, field_spec], { force: force }, destination_root: destination_root).invoke_all
      end

      def build_live_table_and_model
        drop_live_table_and_model
        ActiveRecord::Base.connection.create_table(TABLE_NAME.to_sym) do |t|
          t.string :existing_field
          t.string :existing_unique
          t.integer :existing_status
          t.references :existing_owner
          t.timestamps
        end
        model = Class.new(ApplicationRecord) do
          self.table_name = TABLE_NAME
          enum :existing_status, { active: 0, retired: 1 }, prefix: true
          belongs_to :existing_owner, class_name: "User", optional: true
          validates :existing_field, presence: true
          validates :existing_unique, uniqueness: true
        end
        Object.const_set(CLASS_NAME, model)
      end

      def drop_live_table_and_model
        Object.send(:remove_const, CLASS_NAME) if Object.const_defined?(CLASS_NAME)
        ActiveRecord::Base.connection.drop_table(TABLE_NAME, if_exists: true)
      end

      def model_content
        File.read(File.join(destination_root, "app", "models", "add_field_test_gizmo.rb"))
      end

      def controller_content
        File.read(File.join(destination_root, "app", "controllers", "#{TABLE_NAME}_controller.rb"))
      end

      def constants_content
        File.read(File.join(destination_root, "config", "constants", "core.yml"))
      end

      def shared_enums_content
        File.read(File.join(destination_root, "config", "constants", "shared_enums.yml"))
      end

      def locale_content(locale)
        File.read(File.join(destination_root, "config", "locales", "core", locale, "#{locale}.models.yml"))
      end

      def migration_content(field)
        path = Dir.glob(File.join(destination_root, "db", "migrate", "*_add_#{field}_to_#{TABLE_NAME}.rb")).first
        assert path, "no migration generated for adding #{field}"
        File.read(path)
      end

      def assert_added_to_model(pattern)
        assert_match(pattern, model_content)
      end

      def assert_added_to_controller(pattern)
        assert_match(pattern, controller_content)
      end

      def controller_test_content
        File.read(File.join(destination_root, "test", "controllers", "#{TABLE_NAME}_controller_test.rb"))
      end

      def view_content(name)
        File.read(File.join(destination_root, "app", "views", TABLE_NAME, name))
      end

      def assert_added_to_factory(pattern)
        content = File.read(File.join(destination_root, "test", "factories", "#{TABLE_NAME}.rb"))
        assert_match(pattern, content)
      end

      def assert_added_to_model_test(pattern)
        content = File.read(File.join(destination_root, "test", "models", "add_field_test_gizmo_test.rb"))
        assert_match(pattern, content)
      end

      def assert_added_to_system_test(pattern)
        content = File.read(File.join(destination_root, "test", "system", "#{TABLE_NAME}_system_test.rb"))
        assert_match(pattern, content)
      end

      def assert_added_to_views(field)
        %w[_form.html.erb _header.html.erb _row.html.erb show.html.erb _card.html.erb].each do |view|
          content = File.read(File.join(destination_root, "app", "views", TABLE_NAME, view))
          assert_match(/:#{field}\b/, content, "expected #{field} to be present in #{view}")
        end
        # index.html.erb's own token always carries a _cont suffix (ransack's
        # "contains" predicate), so :field\b never matches there - :field_cont
        # does.
        index_content = File.read(File.join(destination_root, "app", "views", TABLE_NAME, "index.html.erb"))
        assert_match(/:#{field}_cont\b/, index_content, "expected #{field}_cont to be present in index.html.erb")
      end

      def snapshot_all_files
        Dir.glob(File.join(destination_root, "**", "*")).select { |f| File.file?(f) }.sort.to_h { |f| [f, File.read(f)] }
      end
  end
end
