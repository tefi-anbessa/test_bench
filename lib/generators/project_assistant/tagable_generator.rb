require "rails/generators/named_base"
require_relative 'shared/scaffold_helper'
require_relative 'shared/import_helper'

module ProjectAssistant
  class TagableGenerator < Rails::Generators::NamedBase
    include Rails::Generators::ResourceHelpers
    include ProjectAssistant::Shared::ScaffoldHelper
    include ProjectAssistant::Shared::ImportHelper
    source_root File.expand_path("tagable/templates", __dir__)
    class_option :definition, type: :string, desc: "Fields definition file name"

    def validate_name
      @nesting = :tagable
      # Every tagable gets spreadsheet import and export - TagablesController
      # serves both for every tagable type.
      @from_file_import = true
      @namespaced = class_path.any?
      errors = []
      if !@namespaced
        errors << "#{class_name} must be module-prefixed (e.g. Electrical::#{class_name}) - " \
          "every tagable model belongs to a discipline's module"
      elsif (nested_error = nested_module_error)
        errors << nested_error
      else
        paths_to_check(folder).each do |path|
          unless Dir.exist?(path)
            errors << "#{path} not found, module #{module_name} has incomplete folder structure"
          end
        end
      end

      unless model_class_name&.match?(/^[A-Z][a-zA-Z0-9_]*$/)
        errors << "'#{model_class_name}' is not a valid Ruby class name"
      end

      if errors.any?
        say_status :error, "Name validation failed:", :red
        errors.each { |error| say_status :error, "  - #{error}", :red }
        say_status :info, "Please fix the name and try again.", :yellow
        raise Thor::Error, "Aborting generator"
      else
        say_status :info, "Generating tagable model #{model_class_name} in module #{module_name}", :green
      end
    end

    def resolve_fields
      if options[:definition]
        if args.count > 1
          say_status :error, "Cannot process command line arguments and file input together", :red
          raise Thor::Error, "Aborting generator"
        else
          input_fields = load_definition(options[:definition])
        end
      else
        input_fields = prepare_cli(args || [])
      end
      @fields, errors = process_fields(input_fields)
      errors.concat(validate_unique_scopes(@fields, @nesting))
      errors.concat(reject_label_option(@fields, "tagable"))

      if errors.any?
        say_status :error, "Validation errors found:", :red
        errors.each { |error| say_status :error, "  - #{error}", :red }
        say_status :info, "Please fix the errors and run again.", :yellow
        raise Thor::Error, "Aborting generator"
      else
        say_status :info, "All #{@fields.length} fields are valid.", :green if @fields.any?
      end
      field_sets
      warn_fields_without_valid
    end

    def create_model_file
      # Ransack 4.x requires these as strings - a symbol silently matches
      # nothing in its whitelist check, so the condition is dropped instead
      # of raising.
      @ransack_attributes = (@searchable_fields.map { |f| f[:name].to_s } + %w[created_at updated_at]).uniq
      # Every tagable model ransacks through its tag the same way - no
      # per-model policy to vary this, unlike scaffold_generator's nesting
      # options (see app/models/instrument/pressure_gauge.rb for a real,
      # confirmed example of this exact set).
      @ransack_associations = (@selectable_association_fields.map { |f| f[:name].to_s } + %w[tag tag_discipline tag_discipline_project]).uniq
      # The tag's own attributes (service, stage, location, notes) are
      # Import::TagableBase's; polymorphic columns are left out, as for the
      # scaffold generator.
      @importable_attributes = (@attribute_fields.map { |f| f[:name] } +
        @selectable_association_fields.flat_map { |f| association_columns(f[:name], false) }).uniq
      template "model.rb.erb", File.join('app', 'models', "#{file_path}.rb")
    end

    def create_factory_file
      template "factory.rb.erb", File.join('test', 'factories', "#{controller_file_path}.rb")
    end

    def create_model_test_file
      template "model_test.rb.erb", File.join('test', 'models', "#{file_path}_test.rb")
    end

    def create_migration_file
      migration_name = "create_#{singular_table_name}"
      timestamp = Time.now.utc.strftime("%Y%m%d%H%M%S")
      migration_file = File.join(destination_root, 'db', 'migrate', "#{timestamp}_#{migration_name}.rb")
      template "migration.rb.erb", migration_file
    end

    # Named <model>_extension.rb, singular, directly under the discipline's
    # module folder (e.g. app/controllers/electrical/heater_extension.rb) -
    # NOT controller_file_path, which is the pluralized views/tests path.
    # Confirmed against every real tagable extension file.
    def create_controller_extension_file
      template "controller_extension.rb.erb", File.join('app', 'controllers', *class_path, "#{singular_name}_extension.rb")
    end

    def create_view_files
      @form_variables, @scope = set_form_variables(:tagable)
      template "views/index.html.erb", File.join('app', 'views', controller_file_path, 'index.html.erb')
      template "views/_header.html.erb", File.join('app', 'views', controller_file_path, '_header.html.erb')
      template "views/_row.html.erb", File.join('app', 'views', controller_file_path, '_row.html.erb')
      template "views/show.html.erb", File.join('app', 'views', controller_file_path, 'show.html.erb')
      template "views/edit.html.erb", File.join('app', 'views', controller_file_path, 'edit.html.erb')
      template "views/new.html.erb", File.join('app', 'views', controller_file_path, 'new.html.erb')
      template "views/_form.html.erb", File.join('app', 'views', controller_file_path, '_form.html.erb')
      template "views/_card.html.erb", File.join('app', 'views', controller_file_path, '_card.html.erb')
    end

    def create_controller_test_file
      template "controller_test.rb.erb", File.join('test', 'controllers', "#{controller_file_path}_controller_test.rb")
    end

    def create_system_test_file
      template "system_test.rb.erb", File.join('test', 'system', "#{controller_file_path}_system_test.rb")
    end

    def create_import_files
      template "import_service.rb.erb", File.join('app', 'services', 'import', "#{import_key}.rb")
      template "import.html.erb", File.join('app', 'views', controller_file_path, 'import.html.erb')
      # The tag is found by its full tag; TAG0001 is the tag the import
      # system test creates (prefix TAG, serial 1, no suffix).
      create_file File.join('test', 'fixtures', 'files', 'import', "#{import_route_key}.csv"),
        "Tag,#{required_headers.join(',')}\nTAG0001,#{required_values.join(',')}\n"
      template "import_service_test.rb.erb", File.join('test', 'services', 'import', "#{import_key}_test.rb")
      template "import_controller_test.rb.erb", File.join('test', 'controllers', "#{controller_file_path}_import_test.rb")
      template "import_system_test.rb.erb", File.join('test', 'system', "#{controller_file_path}_import_system_test.rb")
    end

    # Register the new type in config/constants/tagable.yml - the registry
    # delegated_type :tagable on Tag reads via Constants.tagable (see
    # app/models/tag.rb) to know every valid tagable_type. No per-model
    # route to add - tagable routes are entirely generic (see
    # config/routes.rb's "Tagable routes" section), so this registry
    # entry, not a route, is what makes the new type real to the app.
    def update_tagable_registry
      registry_file = Pathname.new(File.join(destination_root, "config", "constants", "tagable.yml"))
      if File.exist?(registry_file)
        content = File.read(registry_file)
        entry_pattern = /^[ \t]*-[ \t]*#{Regexp.escape(class_name)}[ \t]*$/
        if content.match?(entry_pattern)
          say_status :info, "#{registry_file.relative_path_from(Rails.root)}: #{class_name} already registered", :yellow
        else
          lines = content.sub(/\n*\z/, "\n").lines
          group_index = lines.index { |line| line.strip == "# #{module_name}" }
          entry = "  - #{class_name}\n"
          if group_index
            lines.insert(group_index + 1, entry)
          else
            lines << "  # #{module_name}\n" << entry
          end
          File.write(registry_file, lines.join) unless options[:pretend]
          say_status :update, "#{registry_file.relative_path_from(Rails.root)}: Registered #{class_name} as a tagable type", :green
        end
      else
        say_status :error, "#{registry_file.relative_path_from(Rails.root)}: Not found", :red
      end
    end

    # Every tagable model reaches its discipline through its own #tag, so
    # it's always Exportable-eligible (see model.rb.erb's #export_row) - no
    # per-model opt-out. See ScaffoldHelper#register_in_exportable_registry.
    def register_as_exportable
      register_in_exportable_registry
    end

    def update_constants
      insert_enum_constants
    end

    def add_translations
      insert_translations
    end
  end
end
