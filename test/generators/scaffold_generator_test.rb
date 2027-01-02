# test/generators/scaffold_generator_test.rb
require 'test_helper'
require Rails.root.join('lib', 'generators', 'project_assistant', 'scaffold_generator').to_s
require Rails.root.join('lib', 'generators', 'project_assistant', 'module_generator').to_s
require Rails.root.join('lib', 'generators', 'project_assistant', 'shared', 'scaffold_helper').to_s

module ProjectAssistant
  class ScaffoldGeneratorTest < Rails::Generators::TestCase
    include ProjectAssistant::Shared::ScaffoldHelper
    tests ProjectAssistant::ScaffoldGenerator
    destination Rails.root.join('tmp', 'generators', 'scaffold')
    setup :prepare_destination

    DEFINITIONS_PATH = "lib/generators/project_assistant/scaffold/definitions"

    setup do
      @class_name = "ExistingModule::NewModel" # Default namespaced class
      # Set the namedbase substitutes
      name_setup_for_test
      @nesting_options = ProjectAssistant::Shared::ScaffoldHelper::VALID_NESTING_OPTIONS

      # Create clean files for testing (avoid conflicts with real app files)
      FileUtils.mkdir_p(File.join(destination_root, 'config'))
      FileUtils.mkdir_p(File.join(destination_root, 'config', 'constants'))
      FileUtils.mkdir_p(File.join(destination_root, 'app', 'models'))

      # Create clean parent model files (one per nesting option) with an
      # insertion point - only the associations/scopes boundary matters for
      # this generator.
      @nesting_options.excluding(:none).each do |parent|
        File.write(File.join(destination_root, 'app', 'models', "#{parent}.rb"), <<~RUBY)
          class #{parent.to_s.classify} < ApplicationRecord
            # === Associations ===
            has_many :things, dependent: :destroy

            # === Scopes ===
          end
        RUBY
      end

      # Create clean routes.rb with insertion points
      File.write(File.join(destination_root, 'config', 'routes.rb'), <<~RUBY)
  Rails.application.routes.draw do
    resources :projects do
      resources :disciplines
    end # project nested routes
    resources :disciplines, shallow: true, only: [] do
      resources :tags
    end # discipline nested routes
    resources :tags, shallow: true, only: [] do
    end # tag nested routes
    resources :documents, shallow: true, only: [] do
    end # document nested routes
    resources :issues, shallow: true, only: [] do
    end # issue nested routes
    # Insertion point for non-nested routes
  end
      RUBY
      
      # Create clean core.yml and shared_enums.yml constants files, with
      # one pre-existing shared enum
      File.write(File.join(destination_root, 'config', 'constants', 'core.yml'), <<~YAML)
nr: "Not Required"
        YAML
      File.write(File.join(destination_root, 'config', 'constants', 'shared_enums.yml'), <<~YAML)
shared_enums:
  existing_shared:
    foo: 0
    bar: 1
        YAML

      File.write(File.join(destination_root, 'config', 'constants', 'exportable.yml'), <<~YAML)
exportable:
  # Core (shared by more than one discipline's module)
  - Location
        YAML

      # Create a clean core models locale file for every locale, with
      # pre-existing entries, for a non-namespaced model's
      # insert_translations and the shared enum/label insertions to edit.
      # The top-level attributes: key (a sibling of activerecord:, matching
      # the real config/locales/core/en/en.models.yml) holds shared labels -
      # existing_note is a pre-existing plain shared label, existing_shared
      # a pre-existing shared enum.
      Locale.full_locales.each do |locale|
        FileUtils.mkdir_p(File.join(destination_root, 'config', 'locales', 'core', locale.to_s))
        File.write(File.join(destination_root, 'config', 'locales', 'core', locale.to_s, "#{locale}.models.yml"), <<~YAML)
        #{locale}:
          attributes:
            existing_note: "Existing note"
          activerecord:
            models:
              existing_core_model:
                one: "Existing Core Model"
                other: "Existing Core Models"
            attributes:
              enums:
                existing_shared:
                  foo: "Foo"
                  bar: "Bar"
              existing_core_model:
                name: "Name"
        YAML
        File.write(File.join(destination_root, 'config', 'locales', 'core', locale.to_s, "#{locale}.views.yml"), <<~YAML)
        #{locale}:
          existing_core_models:
            index:
              title: "Existing Core Models"
        YAML
      end

      # Ensure test app includes config/application.rb
      File.write(File.join(destination_root, 'config/application.rb'), <<~RUBY
        module TestApp
          class Application < Rails::Application
          end
        end
      RUBY
      )

      # Generate the module (silently)
      capture(:stdout) do
        # $stderr.puts "DEBUG (TEST): Calling module generator with module_name #{@module_name}"
        ProjectAssistant::ModuleGenerator.start([@module_name], destination_root: destination_root)
      end

      # Test arguments for the command line: the same data set as the
      # electrical_test definition files, which the "definition formats"
      # test checks. Generator flags (e.g. --pretend) in the file are for
      # command-line use and are left out.
      @args = File.read(Rails.root.join(DEFINITIONS_PATH, "electrical_test.txt")).split.grep_v(/\A--/)

      # Borrow the generator's prepare_cli and process_fields methods.
      input_fields = prepare_cli(@args)
      @fields, errors = process_fields(input_fields)
      if errors.any?
        # $stderr.puts "DEBUG (TEST): Test setup field errors: #{errors.inspect}"
      end
      # Build the generator field sets.
      field_sets
    end
    
    test "module generator setup complete" do
      paths_to_check(@folder).each do |path|
        assert_directory path
      end
    end

    test "generator runs without errors from cli" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args]
      end
      assert_no_match(/error/i, output)
    end

    test "definition formats hold the same data set" do
      cli_fields, cli_errors = process_fields(prepare_cli(@args))
      assert_empty cli_errors
      %w[electrical_test electrical_test_rb].each do |definition|
        fields, errors = process_fields(load_definition(definition))
        assert_empty errors, definition
        assert_equal cli_fields, fields, "#{definition} differs from electrical_test.txt"
      end
    end

    test "the data set covers every option, and every step form" do
      used = @fields.flat_map { |f| f[:options].keys }.uniq
      assert_empty VALID_OPTIONS - %i[uniq unique] - used
      assert((used & %i[uniq unique]).any?)
      steps = @fields.select { |f| f[:options].key?(:step) }.to_h { |f| [f[:name], f[:options][:step]] }
      assert_equal({ "sort_order" => 10, "power" => 0.1, "ratio" => "any", "factor" => "any", "money" => 0.05, "cost" => 0.001 }, steps)
    end

    test "generator runs without errors from definition file v0" do
      output = capture(:stderr) do
        run_generator [@class_name, "--definition=electrical_test"]
      end
      assert_no_match(/error/i, output)
      # code's uniq: [parent, owner] (a real YAML array, not a CLI string)
      # must resolve through the same scope-parsing path as the CLI form,
      # including the multi-association case.
      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "validates :code, uniqueness: { scope: [:parent_id, :owner_id] }"
      end
    end

    test "generator runs without errors from a ruby-format definition file" do
      output = capture(:stderr) do
        run_generator [@class_name, "--definition=electrical_test_rb"]
      end
      assert_no_match(/error/i, output)
      # code's uniq: [:parent, :owner] (a real Ruby Array literal of
      # Symbols, not a CLI string) must resolve through the same
      # scope-parsing path as the CLI form.
      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "validates :code, uniqueness: { scope: [:parent_id, :owner_id] }"
      end
    end

    test "generator runs without errors from definition file" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name],
        { definition: "electrical_test" },
        destination_root: destination_root
      )
      assert_nothing_raised do
        generator.invoke_all
      end
    end

    test "validates name with invalid class name" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        ["ExistingModule::123Invalid", "name:string"],
        {},
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates name with non-existent module" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        ["NonExistent::Heater", "name:string"],
        {},
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates name rejects a nested module" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        ["ExistingModule::SubModule::Heater", "name:string"],
        {},
        destination_root: destination_root
      )
      output = capture(:stdout) do
        assert_raises(Thor::Error) { generator.invoke_all }
      end
      assert_match(/modules can't be nested/, output)
    end

    test "validates correct name format" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, "name:string"],
        {},
        destination_root: destination_root
      )
      assert_nothing_raised do
        generator.invoke_all
      end
    end

    test "generator checks definition file exists" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name],
        { definition: "no-file" },
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "generator rejects :ip fields - only the tagable generator supports it" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, "ingress_protection:ip"],
        {},
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "generator checks nesting option is valid" do
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, "name:string"],
        { nesting: "invalid" },
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "generator rejects --import for unsupported nesting or a --nesting=project model with no discipline field" do
      (@nesting_options - [:project, :discipline]).each do |nesting|
        generator = ProjectAssistant::ScaffoldGenerator.new(
          [@class_name, "name:string"],
          { nesting: nesting.to_s, import: true },
          destination_root: destination_root
        )
        assert_raises(Thor::Error) do
          generator.invoke_all
        end
      end

      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, "name:string"],
        { nesting: "project", import: true },
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "--import's sample row quotes a jsonb value, in the fixture file and the service test" do
      run_generator [@class_name, "name:string:required:valid=Pump", 'tags:jsonb:required:valid=["a","b"]',
        "--nesting=discipline", "--import"]

      assert_file File.join(destination_root, "test", "fixtures", "files", "import", "#{@table_name}.csv") do |content|
        assert_equal [["Name", "Tags"], ["Pump", '["a","b"]']], CSV.parse(content)
      end

      assert_file File.join(destination_root, "test", "services", "import", "existing_module", "new_models_test.rb") do |content|
        literal = content[/csv = ("(?:[^"\\]|\\.)*")$/, 1]
        assert literal, "expected a plain csv string literal in the service test"
        assert_equal [["Name", "Tags"], ["Pump", '["a","b"]']], CSV.parse(literal.undump)
      end
    end

    test "--import wires controller, routes, views and import service for discipline and project nesting" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline", "--import"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        assert_includes content, "include Importable"
        assert_includes content, "include CopyableResource"
        # --import implies --export.
        assert_includes content, "include ExportableResource"
        assert_includes content, "before_action :set_parent, only: %i[index new create import create_import copy create_copies export]"
        assert_includes content, "before_action :require_project!, only: %i[new create edit update import create_import copy create_copies]"
        assert_includes content, "def copy\n      copy_resource\n    end"
        assert_includes content, "def create_copies\n      create_copies_resource\n    end"
        assert_includes content, "def importer_key"
        assert_includes content, "\"existing_module/new_models\""
        assert_includes content, "def authorize_import!"
      end

      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        assert_includes content, "resources :#{@plural_name}, concerns: %i[importable exportable copyable]\n"
      end

      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "IMPORTABLE_ATTRIBUTES = %i[discipline_id name description selector status sort_order power ratio factor money cost switch birthday created flex_field code shared_rating shared_note parent_id owner_id].freeze"
      end

      assert_file File.join(destination_root, "app", "services", "import", "existing_module", "new_models.rb") do |content|
        assert_includes content, "class NewModels < Base"
      end

      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "show.html.erb") do |content|
        assert_includes content, "policy(@#{@singular_name}).copy?"
        assert_includes content, "nav_button(action: :copy, path: new_discipline_#{@singular_table_name}_path(@discipline, copy_from_id: @#{@singular_name}.id), record: @#{@singular_name})"
      end

      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "index.html.erb") do |content|
        assert_includes content, "import_button("
        assert_includes content, "import_discipline_#{@table_name}_path(@discipline) if policy(@discipline.#{@table_name}.build).import?"
        assert_includes content, "copy_discipline_#{@table_name}_path(@discipline) if policy(@discipline.#{@table_name}.build).copy?"
      end

      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "import.html.erb") do |content|
        assert_includes content, "import/upload_form"
      end
      assert_import_view_translations

      assert_file File.join(destination_root, "test", "fixtures", "files", "import", "#{@table_name}.csv")

      assert_file File.join(destination_root, "test", "services", "import", "existing_module", "new_models_test.rb") do |content|
        assert_includes content, "NewModelsTest < ActiveSupport::TestCase"
      end

      assert_file File.join(destination_root, "test", "controllers", @folder, "#{@plural_name}_import_test.rb") do |content|
        assert_includes content, "include TestSetupHelpers"
        refute_includes content, "include ControllerTestHelper"
        assert_includes content, "setup_accredited_users"
      end

      assert_file File.join(destination_root, "test", "system", @folder, "#{@plural_name}_import_system_test.rb") do |content|
        assert_includes content, "include SystemTestHelpers"
      end

      # --nesting=project wires the from-file method only, never bulk copy -
      # CopyableResource's own candidate-list/picker logic only knows how
      # to resolve a source discipline's own project.
      original_class_name = @class_name
      @class_name = original_class_name + "Project"
      name_setup_for_test
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "discipline:references:required", "--nesting=project", "--import"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        assert_includes content, "include Importable"
        refute_includes content, "CopyableResource"
        assert_includes content, "before_action :set_parent, only: %i[index new create import create_import export]"
        refute_includes content, "def copy\n"
        # authorize_import! must actually run a Pundit check for :project
        # nesting too - @discipline is always nil there, so the old
        # @discipline.present? guard silently no-op'd, letting any
        # authenticated user reach import/create_import unauthorized.
        assert_includes content, "authorize new_resource_probe, :import?"
      end

      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        assert_includes content, "resources :#{@plural_name}, concerns: %i[importable exportable]\n"
      end

      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "index.html.erb") do |content|
        assert_includes content, "import_button("
        assert_includes content, "import_project_#{@table_name}_path(@project) if policy(@project.#{@table_name}.build).import?"
      end

      assert_file File.join(destination_root, "test", "controllers", @folder, "#{@plural_name}_import_test.rb") do |content|
        assert_includes content, "setup_projects_and_users"
        refute_includes content, "setup_controller_test"
      end

      assert_file File.join(destination_root, "test", "system", @folder, "#{@plural_name}_import_system_test.rb") do |content|
        assert_includes content, "import_project_#{@table_name}_path(@project)"
      end
      assert_import_view_translations
      @class_name = original_class_name
      name_setup_for_test
    end

    test "--import is omitted entirely without the flag" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        refute_includes content, "CopyableResource"
        refute_includes content, "Importable"
        refute_includes content, "def copy"
      end

      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        assert_includes content, "resources :#{@plural_name}\n"
      end

      refute File.exist?(File.join(destination_root, "app", "services", "import", "existing_module", "new_models.rb"))
    end

    test "generator rejects --export for unsupported nesting" do
      (@nesting_options - [:project, :discipline]).each do |nesting|
        generator = ProjectAssistant::ScaffoldGenerator.new(
          [@class_name, "name:string"],
          { nesting: nesting.to_s, export: true },
          destination_root: destination_root
        )
        assert_raises(Thor::Error) do
          generator.invoke_all
        end
      end
    end

    test "--export wires model, controller, routes, index button, registry and test for discipline nesting" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline", "--export"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "include Exportable"
        assert_includes content, "def export_row"
        assert_includes content, "\"name\" => name,"
        assert_includes content, "\"parent\" => parent&.label,"
        refute_includes content, "\"parent_id\""
        assert_includes content, "\"subject_type\" => subject_type,"
        assert_includes content, "\"subject\" => subject&.long_label,"
        assert_includes content, "def self.export_polymorphic_associations"
        assert_includes content, "%w[subject]"
        assert_includes content, "%w[parent owner]"
        assert_includes content, "def self.export_group_by_keys"
        refute_includes content, "def self.export_scope"
      end

      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        assert_includes content, "include ExportableResource"
        assert_includes content, "before_action :set_parent, only: %i[index new create export]"
        assert_includes content, "def export_model_class\n        #{@class_name}\n      end"
        assert_includes content, "scope_to_parent(policy_scope(#{@class_name})).ransack(params[:q]).result"
        assert_includes content, "authorize new_resource_probe, :export?"
      end

      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        assert_includes content, "resources :#{@plural_name}, concerns: :exportable\n"
      end

      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "index.html.erb") do |content|
        assert_includes content, "policy(@discipline.#{@table_name}.build).export?"
        assert_includes content, "export_button(record: @discipline.#{@table_name}.build,"
        assert_includes content, "export_discipline_#{@table_name}_path(@discipline, q: params[:q]&.to_unsafe_h, group_by: group_by, format: :xlsx)"
      end

      assert_file File.join(destination_root, "config", "constants", "exportable.yml") do |content|
        assert_includes content, "  # #{@module_name}\n  - #{@class_name}\n"
      end

      assert_file File.join(destination_root, "test", "controllers", @folder, "#{@plural_name}_export_test.rb") do |content|
        assert_includes content, "class #{@plural_name.camelize}ExportTest < ActionController::TestCase"
        assert_includes content, "include ExportTestHelper"
        assert_includes content, "get :export, params: { discipline_id: @discipline.id, format: :xlsx, **params }"
      end
    end

    test "--export on a project-nested model overrides export_scope and registers a core model under Core" do
      @class_name = "NewCoreModel"
      name_setup_for_test
      output = capture(:stderr) do
        run_generator [@class_name, "name:string:label", "--nesting=project", "--export"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "models", "new_core_model.rb") do |content|
        assert_includes content, "def self.export_scope(discipline)\n      where(project: discipline.project)\n    end"
        refute_includes content, "def self.export_group_by_keys"
      end

      assert_file File.join(destination_root, "app", "controllers", "new_core_models_controller.rb") do |content|
        assert_includes content, "before_action :set_parent, only: %i[index new create export]"
        refute_includes content, "before_action :require_project!"
      end

      assert_file File.join(destination_root, "config", "constants", "exportable.yml") do |content|
        assert_includes content, "  # Core (shared by more than one discipline's module)\n  - NewCoreModel\n  - Location\n"
      end
    end

    test "--export is omitted entirely without the flag" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        refute_includes content, "Exportable"
        refute_includes content, "def export_row"
      end
      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        refute_includes content, "ExportableResource"
      end
      assert_file File.join(destination_root, "config", "constants", "exportable.yml") do |content|
        refute_includes content, @class_name
      end
      refute File.exist?(File.join(destination_root, "test", "controllers", @folder, "#{@plural_name}_export_test.rb"))
    end

    test "--versions wires paper_trail into model, controller, routes and show view" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline", "--import", "--versions"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "include PaperTrailHistory"
        assert_includes content, "has_paper_trail"
      end

      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        assert_includes content, "include Versionable"
        refute_includes content, "before_action :set_resource"
        assert_match(/def versioned_record\s*@resource\s*end/, content)
      end

      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        assert_includes content, "resources :#{@plural_name}, concerns: %i[importable exportable copyable versionable]\n"
      end

      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "show.html.erb") do |content|
        test_assertions_show_view_versions(content, policy_target: "@#{@singular_name}")
        assert_includes content, "policy(@#{@singular_name}).copy?"
      end

      # Member block alone, without --import's collection block.
      original_class_name = @class_name
      @class_name = original_class_name + "Plain"
      name_setup_for_test
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline", "--versions"]
      end
      assert_no_match(/error/i, output)
      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        assert_includes content, "resources :#{@plural_name}, concerns: :versionable\n"
      end
      @class_name = original_class_name
      name_setup_for_test
    end

    test "--versions is omitted entirely without the flag" do
      output = capture(:stderr) do
        run_generator [@class_name, *@args, "--nesting=discipline"]
      end
      assert_no_match(/error/i, output)

      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        refute_includes content, "has_paper_trail"
        refute_includes content, "PaperTrailHistory"
      end

      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        refute_includes content, "include Versionable"
        refute_includes content, "def versioned_record"
        assert_includes content, "before_action :set_resource, only: %i[show edit update destroy]"
      end

      assert_file File.join(destination_root, "config", "routes.rb") do |content|
        refute_includes content, "show_version"
      end
    end

    test "validates invalid field names" do
      invalid_args = ["123invalid:string", "invalid-name:string", "invalid name:string"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates missing field types" do
      invalid_args = ["name:", "description"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "rejects the binary field type" do
      _fields, errors = process_fields(prepare_cli(["data:binary"]))
      assert errors.any? { |error| error.start_with?("data: unknown field type binary.") }, errors.inspect
    end

    test "validates unknown field types" do
      invalid_args = ["name:invalid_type", "description:unknown"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates unknown field options" do
      invalid_args = ["name:string:invalid_option", "description:text:unknown:another_invalid"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates flag options require a valid boolean" do
      invalid_args = ["name:string:required=5", "description:text:uniq=yes"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates valid options requires a value of the correct type" do
      invalid_args = ["count:integer:valid=5.5", "power:float:valid=true", "switch:boolean:valid=NO"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates keys option requires an array of identifiers" do
      invalid_args = ["select1:enum:keys=5.5", "select2:enum:keys={key1,key2}", "select3:enum_translated:keys=a,b", "select4:enum:keys=[Capital,in-line]"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates scale, precision options on invalid types" do
      invalid_args = ["name:string:precision=5", "description:text:scale=2"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates scale, precision options with invalid value" do
      invalid_args = ["cost:decimal:precision=5.5:scale=-1", "power:float:scale=1e3:precision=high"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates units, si options with invalid types" do
      invalid_args = ["name:string:units=m:si", "description:text:units=J:si", "select1:enum:units=s:si", "count:integer:units=kJ/m2:si"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates si option requires valid boolean value" do
      invalid_args = ["power:float:units=m:si=yes"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates step with non_numeric types" do
      invalid_args = ["name:string:step=1", "description:text:step=.1", "select1:enum:step=100", "flex:jsonb:step", "parent:references:step=1", "created:date:step=1"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates step value is decimal" do
      invalid_args = ["power:float:units=m:si=true:step=string"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "step accepts any, and numeric steps are plain numbers" do
      fields, errors = process_fields(prepare_cli(["power:float:step=ANY", "count:integer:step=10", "money:decimal:scale=2:step=.05"]))
      assert_empty errors
      steps = fields.to_h { |f| [f[:name], f[:options][:step]] }
      assert_equal({ "power" => "any", "count" => 10, "money" => 0.05 }, steps)
      assert_equal "0.05", steps["money"].inspect
    end

    test "a decimal without step takes it from its scale" do
      fields, errors = process_fields(prepare_cli(["money:decimal:scale=2", "whole:decimal:scale=0"]))
      assert_empty errors
      assert_equal({ "money" => 0.01, "whole" => 1 }, fields.to_h { |f| [f[:name], f[:options][:step]] })
    end

    test "a decimal without step or scale is rejected" do
      _fields, errors = process_fields(prepare_cli(["money:decimal:precision=7"]))
      assert_includes errors, "money: a decimal field needs :step, or :scale to derive it from."
    end

    test "max and min are plain numbers, only for numeric types" do
      fields, errors = process_fields(prepare_cli(["count:integer:min=0:max=10", "power:float:min=-1.5:max=2.5", "money:decimal:scale=2:min=.5"]))
      assert_empty errors
      assert_equal({ "count" => [0, 10], "power" => [-1.5, 2.5], "money" => [0.5, nil] },
        fields.to_h { |f| [f[:name], f[:options].values_at(:min, :max)] })

      _fields, errors = process_fields(prepare_cli(["name:string:max=5", "created:date:min=1"]))
      assert_includes errors, "name: max is not a valid option for string"
      assert_includes errors, "created: min is not a valid option for date"
    end

    test "validates max and min values" do
      _fields, errors = process_fields(prepare_cli(["count:integer:min=0.5", "power:float:max=high"]))
      assert_includes errors, "count option min: must be a number valid for integer."
      assert_includes errors, "power option max: must be a number valid for float."

      _fields, errors = process_fields(prepare_cli(["count:integer:min=10:max=5"]))
      assert_includes errors, "count: min can't be greater than max."

      _fields, errors = process_fields(prepare_cli(["count:integer:min=0:max=10:valid=11", "power:float:min=1:valid=0.5"]))
      assert_includes errors, "count: valid must be between min and max."
      assert_includes errors, "power: valid must be between min and max."
    end

    test "a jsonb valid option is parsed from JSON text, and must be an object or array" do
      fields, errors = process_fields(prepare_cli(['tags:jsonb:valid=["a","b"]']))
      assert_empty errors
      assert_equal ["a", "b"], fields.first[:options][:valid]

      _fields, errors = process_fields(prepare_cli(["notes:jsonb:valid=plain text", "count:jsonb:valid=42", "broken:jsonb:valid=[1,"]))
      assert errors.any? { |error| error.start_with?("notes option valid: Invalid jsonb value") }
      assert errors.any? { |error| error.start_with?("count option valid: Invalid jsonb value") }
      assert errors.any? { |error| error.start_with?("broken option valid: Invalid jsonb value") }
    end

    test "a jsonb valid option from a definition file keeps its structure" do
      fields, errors = process_fields([{ name: "accessories", type: "jsonb", options: { valid: { Snubber: "Required" } } }])
      assert_empty errors
      assert_equal({ Snubber: "Required" }, fields.first[:options][:valid])
    end

    test "max, min, step and units are written to the form's number field, display-only options aren't" do
      run_generator [@class_name, "name:string:valid=Test_name", "count:integer:step=5:min=0:max=100:valid=10",
        "power:decimal:precision=5:scale=2:units=W:si:valid=1.5"]
      assert_file File.join(destination_root, "app", "views", @folder, @plural_name, "_form.html.erb") do |content|
        assert_includes content, "form_field(f, :count, type: :number, step: 5, min: 0, max: 100)"
        assert_includes content, "form_field(f, :power, type: :number, units: \"W\", step: 0.01)"
      end
    end

    test "a float without step accepts any value" do
      fields, errors = process_fields(prepare_cli(["power:float:precision=5"]))
      assert_empty errors
      assert_equal "any", fields.first[:options][:step]
    end

    test "validates option key is valid" do
      invalid_args = ["power:float:units=m:si=true:invalid=string"]
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, *invalid_args],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        generator.invoke_all
      end
    end

    test "validates only one field has the label option" do
      fields, errors = process_fields(prepare_cli(["name:string:label", "code:string:label"]))
      assert_empty errors
      assert_includes validate_label_field(fields), "Only one field can have the label option - found name, code."
    end

    test "validates label isn't an association option" do
      _fields, errors = process_fields(prepare_cli(["owner:belongs_to:label"]))
      assert_includes errors, "owner: label is not a valid option for belongs_to."
    end

    test "warns and generates no label or long_label without a label field" do
      output = run_generator [@class_name, "name:string:valid=Test_name", "--nesting=discipline"]
      assert_match(/No field has the label option, so label and long_label aren't generated/, output)
      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        refute_includes content, "def label"
        refute_includes content, "def long_label"
      end
    end

    test "a label field generates label and a long_label chained from the nesting parent" do
      output = run_generator [@class_name, "name:string:label:valid=Test_name", "--nesting=discipline"]
      refute_match(/No field has the label option/, output)
      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "def label\n      name\n    end"
        assert_includes content, "def long_label\n      project.chain_label(discipline.long_label, label)\n    end"
      end
    end

    test "validates polymorphic is only for references and belongs_to" do
      _fields, errors = process_fields(prepare_cli(["name:string:polymorphic"]))
      assert_includes errors, "name: polymorphic is not a valid option for string."
    end

    test "validates polymorphic can't be combined with valid or unique" do
      ["subject:references:polymorphic:valid=1", "subject:references:polymorphic:unique",
       "subject:references:polymorphic:uniq=owner"].each do |arg|
        _fields, errors = process_fields(prepare_cli([arg]))
        assert_includes errors, "subject: polymorphic can't be combined with valid or unique.", arg
      end
    end

    test "a unique association's index is on its foreign key - its own reference index, or composite when scoped" do
      run_generator [@class_name, "parent:references:unique=owner", "owner:belongs_to:unique"]
      migration_file = Dir.glob(File.join(destination_root, "db", "migrate", "*_create_#{@singular_table_name}.rb")).first
      assert_file migration_file do |content|
        assert_includes content, "t.references :owner, foreign_key: true, index: { unique: true }\n"
        assert_includes content, "t.references :parent, foreign_key: true\n"
        assert_includes content, "add_index :#{@table_name}, [:owner_id, :parent_id], unique: true"
        refute_match(/add_index :#{@table_name}, \[:owner_id\]/, content)
        refute_match(/add_index :#{@table_name}, \[[^\]]*:(?:owner|parent)\b(?!_id)/, content)
      end
      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "validates :owner, uniqueness: true"
        assert_includes content, "validates :parent, uniqueness: { scope: :owner_id }"
      end
      assert_file File.join(destination_root, "test", "models", @folder, "#{@singular_name}_test.rb") do |content|
        assert_includes content, "test_unique_fields(:owner, parent: [:owner])"
      end
    end

    test "generates a required polymorphic association, warning there's no factory owner" do
      output = run_generator [@class_name, "body:text:valid=Comment_body", "commentable:references:polymorphic:required"]
      assert_match(/No factory default for polymorphic commentable/, output)

      migration_file = Dir.glob(File.join(destination_root, "db", "migrate", "*_create_#{@singular_table_name}.rb")).first
      assert_file migration_file do |content|
        assert_includes content, "t.references :commentable, polymorphic: true, index: true\n"
      end
      assert_file File.join(destination_root, "app", "models", @folder, "#{@singular_name}.rb") do |content|
        assert_includes content, "belongs_to :commentable, polymorphic: true\n"
        assert_includes content, "validates :commentable, presence: true"
      end
      assert_file File.join(destination_root, "app", "controllers", @folder, "#{@plural_name}_controller.rb") do |content|
        assert_match(/\.permit\(:body\)/, content)
      end
    end

    test "creates model" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced model: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        assert_file File.join(destination_root, 'app', 'models', @folder, "#{@singular_name}.rb") do |content|
          assert_includes content, "module #{@module_name}"
          assert_includes content, "class #{@model_class_name} < Base"
          test_assertions_model(content, nesting)
        end
      end
      # Core model: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        assert_file File.join(destination_root, 'app', 'models', "#{@singular_name}.rb") do |content|
          assert_includes content, "class #{@model_class_name} < ApplicationRecord"
          test_assertions_model(content, nesting)
        end
      end

    end

    test "creates factory" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced factory
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        factory_file = File.join(destination_root, 'test', 'factories', folder, 
          "#{@plural_name}.rb")
        assert_file factory_file do |content|
          test_assertions_factory(content, nesting)
        end
      end
      # Core factory
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        factory_file = File.join(destination_root, 'test', 'factories', folder, 
          "#{@plural_name}.rb")
        assert_file factory_file do |content|
          test_assertions_factory(content, nesting)
        end
      end

    end

    test "creates model test" do
      run_generator [@class_name, *@args]
      assert_file File.join(destination_root, 'test', 'models', @folder, "#{@singular_name}_test.rb") do |content|
        assert_includes content, "module #{@module_name}"
        test_assertions_model_test(content)
      # Core model test
      @class_name = @model_class_name
      name_setup_for_test
      run_generator [@class_name, *@args]
      assert_file File.join(destination_root, 'test', 'models', "#{@singular_name}_test.rb") do |content|
        test_assertions_model_test(content)
        end
      end
    end

    test "creates migration" do
      migration_dir = File.join(destination_root, "db", "migrate")
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced model: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        migration_file = Dir.glob(File.join(migration_dir, "*_create_#{@singular_table_name}.rb")).first
        assert_file migration_file do |content|
          test_assertions_migration(content, nesting)
        end
      end
      # Core model: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        
        migration_file = Dir.glob(File.join(migration_dir, "*_create_#{@singular_table_name}.rb")).first
        assert_file migration_file do |content|
          test_assertions_migration(content, nesting)
        end
      end

    end

    test "a unique scope that isn't another field or the nesting is rejected" do
      @class_name = "BadScopeGizmo"
      name_setup_for_test
      generator = ProjectAssistant::ScaffoldGenerator.new(
        [@class_name, "name:string:valid=Widget:unique=discipline", "--nesting=project"],
        {},
        destination_root: destination_root)
      assert_raises(Thor::Error) do
        capture(:stdout) { generator.invoke_all }
      end
    end

    test "creates policy" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced model: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        policy_file = File.join(destination_root, 'app', 'policies', @folder, 
          "#{@singular_name}_policy.rb")
        assert_file policy_file do |content|
          assert_includes content, "module #{@module_name}"
          test_assertions_policy(content, nesting)
        end
      end
      # Core policy: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        policy_file = File.join(destination_root, 'app', 'policies', @folder, 
          "#{@singular_name}_policy.rb")
        assert_file policy_file do |content|
          test_assertions_policy(content, nesting)
        end
      end
    end

    test "creates policy test" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced policy: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        policy_test_file = File.join(destination_root, 'test', 'policies', @folder, 
          "#{@singular_name}_policy_test.rb")
        assert_file policy_test_file do |content|
          assert_includes content, "module #{@module_name}"
          test_assertions_policy_test(content, nesting)
        end
      end
      # Core policy: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        policy_test_file = File.join(destination_root, 'test', 'policies', @folder, 
          "#{@singular_name}_policy_test.rb")
        assert_file policy_test_file do |content|
          test_assertions_policy_test(content, nesting)
        end
      end
    end

    test "creates controller" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced policy: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        controller_file = File.join(destination_root, 'app', 'controllers', @folder,
          "#{@plural_name}_controller.rb")
        assert_file controller_file do |content|
          test_assertions_controller(content, nesting)
        end
      end
      # Core controller: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        controller_file = File.join(destination_root, 'app', 'controllers', @folder, 
          "#{@plural_name}_controller.rb")
        assert_file controller_file do |content|
          test_assertions_controller(content, nesting)
        end
      end
    end

    test "creates views" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced views: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        views_dir = File.join(destination_root, 'app', 'views', @folder, @plural_name)

        # index.html.erb
        assert_file File.join(views_dir, 'index.html.erb') do |content|
          test_assertions_index_view(content, nesting)
        end

        # _header.html.erb
        assert_file File.join(views_dir, '_header.html.erb') do |content|
          test_assertions_header_view(content, nesting)
        end

        # _row.html.erb
        assert_file File.join(views_dir, "_row.html.erb") do |content|
          test_assertions_row_view(content, nesting)
        end
      
        # show.html.erb
        assert_file File.join(views_dir, "show.html.erb") do |content|
          test_assertions_show_view(content, nesting)
        end
      
        # new.html.erb
        assert_file File.join(views_dir, "new.html.erb") do |content|
          test_assertions_new_view(content, nesting)
        end
      
        # edit.html.erb
        assert_file File.join(views_dir, "edit.html.erb") do |content|
          test_assertions_edit_view(content, nesting)
        end
      
        # _form.html.erb
        assert_file File.join(views_dir, "_form.html.erb") do |content|
          test_assertions_form_view(content, nesting)
        end
      
        # _card.html.erb
        assert_file File.join(views_dir, "_card.html.erb") do |content|
          test_assertions_card_view(content, nesting)
        end
      end

      # Core views: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        views_dir = File.join(destination_root, 'app', 'views', @folder, @plural_name)

        # index.html.erb
        assert_file File.join(views_dir, 'index.html.erb') do |content|
          test_assertions_index_view(content, nesting)
        end

        # _header.html.erb
        assert_file File.join(views_dir, '_header.html.erb') do |content|
          test_assertions_header_view(content, nesting)
        end

        # _row.html.erb
        assert_file File.join(views_dir, "_row.html.erb") do |content|
          test_assertions_row_view(content, nesting)
        end
      
        # show.html.erb
        assert_file File.join(views_dir, "show.html.erb") do |content|
          test_assertions_show_view(content, nesting)
        end
      
        # new.html.erb
        assert_file File.join(views_dir, "new.html.erb") do |content|
          test_assertions_new_view(content, nesting)
        end
      
        # edit.html.erb
        assert_file File.join(views_dir, "edit.html.erb") do |content|
          test_assertions_edit_view(content, nesting)
        end
      
        # _form.html.erb
        assert_file File.join(views_dir, "_form.html.erb") do |content|
          test_assertions_form_view(content, nesting)
        end
      
        # _card.html.erb
        assert_file File.join(views_dir, "_card.html.erb") do |content|
          test_assertions_card_view(content, nesting)
        end
      end
      
      # Skip cleanup for this test to examine generated files
      @skip_cleanup = true
    end

    test "creates controller test" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      # Namespaced controller: Set class name with namespace module
      @nesting_options.each do |nesting|
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        controller_test_file = File.join(destination_root, 'test', 'controllers', folder, 
          "#{@plural_name}_controller_test.rb")
        assert_file controller_test_file do |content|
          assert_includes content, "module #{@module_name}"
          test_assertions_controller_test(content, nesting)
        end
      end
      # Core controller: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        controller_test_file = File.join(destination_root, 'test', 'controllers', folder, 
          "#{@plural_name}_controller_test.rb")
        assert_file controller_test_file do |content|
          test_assertions_controller_test(content, nesting)
        end
      end
    end

    test "creates system test" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      @nesting_options.each do |nesting|
        # Namespaced policy: Set class name with namespace module
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        system_test_file = File.join(destination_root, 'test', 'system', folder, 
        "#{@plural_name}_system_test.rb")
        assert_file system_test_file do |content|
          assert_includes content, "module #{@module_name}"
          test_assertions_system_test(content, nesting)
        end
      end
      # Core controller: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        system_test_file = File.join(destination_root, 'test', 'system', folder, 
        "#{@plural_name}_system_test.rb")
        assert_file system_test_file do |content|
          test_assertions_system_test(content, nesting)
        end
      end
    end

    test "updates routes file" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      @nesting_options.each do |nesting|
        # Namespaced policy: Set class name with namespace module
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        routes_file = File.join(destination_root, "config", "routes.rb")
        assert_file routes_file do |content|
          assert_match(/resources\s+:#{@plural_name}/, content)
        end
      end
      # Core controller: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        routes_file = File.join(destination_root, "config", "routes.rb")
        assert_file routes_file do |content|
          assert_match(/resources\s+:#{@plural_name}/, content)
        end
      end
    end

    test "adds the reverse has_many to the parent model for every nesting option" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      parents = @nesting_options.excluding(:none)
      [original_class_name, original_model_class_name].each do |base_name|
        @nesting_options.each do |nesting|
          @class_name = base_name + nesting.to_s.classify
          # Reset the namedbase substitutes
          name_setup_for_test
          run_generator [@class_name, *@args, "--nesting=#{nesting}"]
          association = if @namespaced
            /has_many :#{@table_name}, class_name: "#{@class_name}", dependent: :destroy\n\n\s*# === Scopes ===/
          else
            /has_many :#{@table_name}, dependent: :destroy\n\n\s*# === Scopes ===/
          end
          parents.each do |parent|
            assert_file File.join(destination_root, "app", "models", "#{parent}.rb") do |content|
              if parent == nesting
                assert_match(association, content)
              else
                refute_match(/has_many :#{@table_name}\b/, content)
              end
            end
          end
        end
      end
    end

    test "adds enum constants" do
      original_class_name = @class_name
      original_model_class_name = @model_class_name
      @nesting_options.each do |nesting|
        # Namespaced policy: Set class name with namespace module
        @class_name = original_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        constants_file = File.join(destination_root, 'config', 'constants', "#{module_name.underscore}.yml")
        assert_file constants_file do |content|
          assert_includes content, "#{@singular_name}:"
          own_enum_fields.each do |f|
            assert_includes content, "#{f[:name]}:"
            f[:options][:keys].each_with_index do |key, index|
              assert_includes content, "#{key}: #{index}"
            end
          end
        end
        model_constants = YAML.load_file(constants_file).dig(module_name.underscore, @singular_name)
        shared_enum_fields.each do |f|
          refute model_constants&.key?(f[:name].to_s), "#{f[:name]} must not be defined under the model's own constants"
        end
        assert_shared_enum_constants
      end
      # Core controller: Set class name without namespace module
      @nesting_options.each do |nesting|
        @class_name = original_model_class_name + nesting.to_s.classify
        # Reset the namedbase substitutes
        name_setup_for_test
        run_generator [@class_name, *@args, "--nesting=#{nesting}"]
        constants_file = File.join(destination_root, 'config', 'constants', "core.yml")
        assert_file constants_file do |content|
          assert_includes content, "#{@singular_name}:"
          own_enum_fields.each do |f|
            assert_includes content, "#{f[:name]}:"
            f[:options][:keys].each_with_index do |key, index|
              assert_includes content, "#{key}: #{index}"
            end
          end
        end
        model_constants = YAML.load_file(constants_file)[@singular_name]
        shared_enum_fields.each do |f|
          refute model_constants&.key?(f[:name].to_s), "#{f[:name]} must not be defined under the model's own constants"
        end
        assert_shared_enum_constants
      end
    end

    test "adds empty hash to constants when model has no enum fields" do
      # An empty hash, not a bare key, so Constants.<module>.<model> is a
      # Hash rather than nil - same clobber-on-merge reasoning as
      # module_generator's own {} fix.
      no_enum_args = ['name:string:required:valid=Test_name']
      run_generator [@class_name, *no_enum_args]
      constants_file = File.join(destination_root, 'config', 'constants', "#{module_name.underscore}.yml")
      assert_file constants_file do |content|
        assert_match(/#{@singular_name}: \{\}/, content)
      end
    end

    test "creates model translations" do
      run_generator [@class_name, *@args]
      Locale.full_locales.each do |locale|

        # Check models file
        models_file = File.join(destination_root, "config", "locales", folder,
          locale.to_s, "#{locale.to_s}.#{module_name.underscore}.models.yml")
        assert_file models_file do |content|
          # Models key is namespaced (module/model, matching Rails' own
          # model_name.i18n_key convention) and pluralized (one/other),
          # not a flat string - see config/locales/electrical/en/en.electrical.models.yml
          assert_match(/#{folder}\/#{@singular_name}:\s*\n\s*one:\s+"#{@model_class_name.underscore.humanize}"/, content)
          assert_match(/other:\s+"#{@model_class_name.underscore.humanize.pluralize}"/, content)
          own_label_fields.each do |field|
            assert_match(/#{field[:name]}:\s+\"#{field[:name].humanize}\"/, content)
          end
          shared_label_fields.each do |field|
            refute_match(/^\s+#{field[:name]}:/, content)
          end
        end
        assert_shared_labels(locale)
      end
    end

    test "nests a non-namespaced (core) model's translations correctly" do
      # Regression test: insert_translations used to indent a new model's
      # own key one level too shallow for a non-namespaced model (correct
      # by coincidence for a single-level-namespaced one), making it a
      # sibling of models:/attributes: instead of their child - silently
      # merging its content into whatever key preceded it. Loose
      # substring/regex assertions can't catch that; only an actual parse
      # of the YAML structure can.
      core_models_file = File.join(destination_root, 'config', 'locales', 'core', 'en', 'en.models.yml')
      @class_name = @model_class_name
      name_setup_for_test
      run_generator [@class_name, *@args, "--nesting=none"]

      activerecord = YAML.load_file(core_models_file)["en"]["activerecord"]
      assert_equal "Existing Core Model", activerecord.dig("models", "existing_core_model", "one")
      assert_equal @human_name, activerecord.dig("models", @singular_name, "one")
      assert_equal "Name", activerecord.dig("attributes", "existing_core_model", "name")
      own_label_fields.each do |field|
        assert_equal field[:name].humanize, activerecord.dig("attributes", @singular_name, field[:name].to_s)
      end
      shared_label_fields.each do |field|
        assert_nil activerecord.dig("attributes", @singular_name, field[:name].to_s)
      end
      Locale.full_locales.each { |locale| assert_shared_labels(locale) }

      Locale.full_locales.each do |locale|
        views = YAML.load_file(File.join(destination_root, 'config', 'locales', 'core', locale.to_s, "#{locale}.views.yml"))[locale.to_s]
        assert_equal "Existing Core Models", views.dig("existing_core_models", "index", "title")
        assert_equal @human_name.pluralize, views.dig(@plural_name, "index", "title")
        refute views["existing_core_models"].key?(@plural_name)
      end
    end

    test "creates views translations" do
      run_generator [@class_name, *@args]
      Locale.full_locales.each do |locale|
      views_file = File.join(destination_root, "config", "locales", folder, 
            locale.to_s, "#{locale.to_s}.#{module_name.underscore}.views.yml")
        assert_file views_file do |content|
          assert_match(/#{@plural_name}:/, content)
          assert_match(/title:\s*"#{@human_name.pluralize}"/, content)
          assert_match(/header:\s*"#{@human_name.pluralize} Schedule for %{scope_text}"/, content)
          assert_match(/title:\s*"Edit #{@human_name}"/, content)
          assert_match(/header:\s*"Edit #{@human_name}: %{label}"/, content)
          assert_match(/title:\s*"New #{@human_name}"/, content)
          assert_match(/header:\s*"New #{@human_name} in %{scope_text}"/, content)
          assert_match(/title:\s*"#{@human_name}"/, content)
          assert_match(/header:\s*"#{@human_name}: %{label}"/, content)
        end
      end
    end

    test "handles enum_translated fields correctly in translations" do
      run_generator [@class_name, *@args]
      enum_translated_fields = @fields.select { |f| f[:type] == :enum_translated }
      own_translated, shared_translated = enum_translated_fields.partition { |f| shared_enum_name(f).nil? }
      assert own_translated.any?, "@args needs a non-shared :enum_translated field"
      assert shared_translated.any?, "@args needs a shared :enum_translated field"
      Locale.full_locales.each do |locale|
        # Non-shared: label and values in the model's own models file
        models_file = File.join(destination_root, "config", "locales", folder,
          locale.to_s, "#{locale.to_s}.#{module_name.underscore}.models.yml")
        assert_file models_file do |content|
          own_translated.each do |field|
            assert_match(/#{field[:name]}:\s+\"#{field[:name].humanize}\"/, content)
            assert_match(/#{field[:name].pluralize}/, content)
          end
          shared_translated.each do |field|
            refute_match(/#{field[:name]}/, content)
          end
        end
        # Shared: label at top-level attributes, values under activerecord.attributes.enums
        root = YAML.load_file(core_models_file(locale))[locale.to_s]
        shared_translated.each do |field|
          assert_equal field[:name].humanize, root.dig("attributes", field[:name].to_s)
          field[:options][:keys].each do |key|
            assert_equal key.to_s.humanize, root.dig("activerecord", "attributes", "enums", field[:name].to_s, key.to_s)
          end
        end
      end
    end

    test "warns about attribute fields with no valid value" do
      output = run_generator [@class_name, *@args]
      assert_match(/No :valid value for birthday, created, flex_field, shared_note\b/, output)
    end

    test "gives no valid value warning when every attribute field has one" do
      output = run_generator [@class_name, "name:string:valid=Test_name", "status:enum:keys=[a,b]", "owner:belongs_to"]
      refute_match(/No :valid value/, output)
    end

    test "reuses an existing shared label in a new model" do
      @class_name = @model_class_name
      name_setup_for_test
      run_generator [@class_name, "name:string:required", "existing_note:string:shared", "--nesting=none"]

      Locale.full_locales.each do |locale|
        file = core_models_file(locale)
        content = File.read(file)
        # Not redefined - the pre-existing label is the only one.
        assert_equal 1, content.scan(/^\s+existing_note:/).size
        root = YAML.load_file(file)[locale.to_s]
        assert_equal "Existing note", root.dig("attributes", "existing_note")
        refute root.dig("activerecord", "attributes", @singular_name, "existing_note")
      end
    end

    test "reuses an existing shared enum in a new model - issue #21" do
      core_models_file = File.join(destination_root, 'config', 'locales', 'core', 'en', 'en.models.yml')
      constants_file = File.join(destination_root, 'config', 'constants', 'shared_enums.yml')
      @class_name = @model_class_name
      name_setup_for_test
      # :shared is a boolean, not an alias - reusing an existing shared enum
      # means naming the field after it, not inventing a different name.
      run_generator [@class_name, "name:string:required", "existing_shared:enum:shared", "--nesting=none"]

      assert_file File.join(destination_root, "app", "models", "#{@singular_name}.rb") do |content|
        assert_match(/enum :existing_shared, Constants\.shared_enums\.existing_shared\.to_h, prefix: true/, content)
      end
      # Nothing added under shared_enums.existing_shared itself - it already has
      # everything this field needs.
      content = File.read(constants_file)
      assert_equal 1, content.scan(/^\s+existing_shared:\n/).size
      assert_match(/existing_shared:\n\s+foo: 0\n\s+bar: 1\n/, content)

      root = YAML.load_file(core_models_file)["en"]
      # The field's own label is shared right along with its value set -
      # not written under this model's own activerecord.attributes at all.
      assert_equal "Existing shared", root.dig("attributes", "existing_shared")
      refute root.dig("activerecord", "attributes", @singular_name, "existing_shared")
    end

    test "defines a new shared enum from a new model - issue #21" do
      core_models_file = File.join(destination_root, 'config', 'locales', 'core', 'en', 'en.models.yml')
      constants_file = File.join(destination_root, 'config', 'constants', 'shared_enums.yml')
      @class_name = @model_class_name
      name_setup_for_test
      run_generator [@class_name, "name:string:required", "brand_new_shared:enum_translated:shared:keys=alpha,beta", "--nesting=none"]

      assert_file File.join(destination_root, "app", "models", "#{@singular_name}.rb") do |content|
        assert_match(/enum :brand_new_shared, Constants\.shared_enums\.brand_new_shared\.to_h, prefix: true/, content)
      end
      # Defined under the top-level shared_enums: key, not this model's own.
      assert_match(/shared_enums:\n(.*\n)*?\s+brand_new_shared:\n\s+alpha: 0\n\s+beta: 1\n/, File.read(constants_file))
      refute_match(/brand_new_shared/, File.read(File.join(destination_root, 'config', 'constants', 'core.yml')))

      root = YAML.load_file(core_models_file)["en"]
      assert_equal "Brand new shared", root.dig("attributes", "brand_new_shared")
      refute root.dig("activerecord", "attributes", @singular_name, "brand_new_shared")
      assert_equal "Alpha", root.dig("activerecord", "attributes", "enums", "brand_new_shared", "alpha")
    end

    private

    def own_enum_fields
      @enum_fields.reject { |f| shared_enum_name(f) }
    end

    def shared_enum_fields
      @enum_fields.select { |f| shared_enum_name(f) }
    end

    def shared_label_fields
      @fields.select { |f| shared_label?(f) }
    end

    # The import view's t(".title")/t(".header") resolve under the model's
    # own views key, so import: must be nested there in every locale.
    def assert_import_view_translations
      Locale.full_locales.each do |locale|
        views_file = File.join(destination_root, "config", "locales", folder,
          locale.to_s, "#{locale}.#{module_name.underscore}.views.yml")
        import = YAML.load_file(views_file).dig(locale.to_s, module_name.underscore, @plural_name, "import")
        assert import, "Expected #{locale} import: translations under #{module_name.underscore}.#{@plural_name}"
        assert import["title"].present?
        assert import["header"].present?
      end
    end

    def core_models_file(locale)
      File.join(destination_root, 'config', 'locales', 'core', locale.to_s, "#{locale}.models.yml")
    end

    # Each shared enum field is defined exactly once under shared_enums.yml's
    # top-level shared_enums: key, however many models have used it.
    def assert_shared_enum_constants
      assert shared_enum_fields.any?, "@args needs a shared enum field"
      shared_enums_file = File.join(destination_root, 'config', 'constants', 'shared_enums.yml')
      content = File.read(shared_enums_file)
      enums = YAML.load_file(shared_enums_file)["shared_enums"]
      shared_enum_fields.each do |f|
        assert_equal 1, content.scan(/^\s+#{f[:name]}:\n/).size
        expected = f[:options][:keys].each_with_index.to_h { |key, index| [key.to_s, index] }
        assert_equal expected, enums[f[:name].to_s]
      end
    end

    # Each shared-label field's label is at the locale's top-level
    # attributes: key, alongside the pre-existing shared label.
    def assert_shared_labels(locale)
      assert shared_label_fields.any?, "@args needs a shared label field"
      root = YAML.load_file(core_models_file(locale))[locale.to_s]
      assert_equal "Existing note", root.dig("attributes", "existing_note")
      shared_label_fields.each do |f|
        assert_equal f[:name].humanize, root.dig("attributes", f[:name].to_s)
      end
    end

    # Required to allow sharing of some scaffold_helper methods in tests.
    def class_name
      @class_name
    end

    def singular_name
      @model_class_name.underscore # "new_model"
    end

    def plural_name
      @singular_name.pluralize # "new_models"
    end

    def table_name
      [*@class_path, @singular_name.pluralize].join"_" # "existing_module_new_models"; "new_models"
    end

    def singular_table_name
      [*@class_path, @singular_name].join"_" # "existing_module_new_model"; "new_model"
    end

    # A destination per test process, so parallel workers (this file has
    # more tests than the parallelization threshold) don't overwrite or
    # delete each other's generated files.
    def destination_root
      @destination_root ||= Rails.root.join('tmp', 'generators', 'scaffold', "worker_#{Process.pid}").to_s
    end

    def teardown
      # Skip cleanup if flag is set
      return if @skip_cleanup
      super
    end
  end
end