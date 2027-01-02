require "rails/generators/named_base"
require_relative 'shared/scaffold_helper'
require_relative 'shared/import_helper'

module ProjectAssistant
  class ScaffoldGenerator < Rails::Generators::NamedBase
    include Rails::Generators::ResourceHelpers
    include ProjectAssistant::Shared::ScaffoldHelper
    include ProjectAssistant::Shared::ImportHelper
    source_root File.expand_path("scaffold/templates", __dir__)
    class_option :definition, type: :string, desc: "Fields definition file name"
    class_option :nesting, type: :string,
      desc: "Parent class, options: #{VALID_NESTING_OPTIONS.join(', ')} (none is default)"
    class_option :import, type: :boolean, default: false,
      desc: "Add spreadsheet import (from file), export (as --export) and, for --nesting=discipline, copy-from-another-project " \
        "support too (see app/controllers/concerns/importable.rb and copyable_resource.rb) - the from-file " \
        "method needs --nesting=project or --nesting=discipline; the from-project method needs --nesting=discipline"
    class_option :export, type: :boolean, default: false,
      desc: "Add spreadsheet export of the index (see app/controllers/concerns/exportable_resource.rb): " \
        "Exportable with an export_row on the model, the export action, route and index button, and the " \
        "model's entry in config/constants/exportable.yml - needs --nesting=project or --nesting=discipline"
    class_option :versions, type: :boolean, default: false,
      desc: "Add paper_trail version history: has_paper_trail and PaperTrailHistory on the model, Versionable " \
        "on the controller, version routes, and the history card, banner and restore button on the show view"

    def validate_nesting
      # $stderr.puts "DEBUG (GENERATOR): options[:nesting]: #{options[:nesting].inspect} (#{options[:nesting].class})"
      errors = []
      if options[:nesting].present?
        unless VALID_NESTING_OPTIONS.map(&:to_s).include?(options[:nesting])
          errors << "Invalid nesting option #{options[:nesting]}"
        end
        @nesting = options[:nesting].to_sym
      else
        @nesting = :none
      end

      if errors.any?
        # $stderr.puts "DEBUG (GENERATOR): nesting errors: #{errors.inspect}"
        say_status :error, "Nesting option validation failed:", :red
        errors.each { |error| say_status :error, "  - #{error}", :red }
        say_status :info, "Please use valid nesting option and try again.", :yellow
        raise Thor::Error, "Aborting generator"
      end
      say_status :info, "Running generator with nesting option #{@nesting}", :green
      @versioned = options[:versions]
      # $stderr.puts "DEBUG (GENERATOR): nesting: #{@nesting.inspect} (#{@nesting.class})"
      # $stderr.puts "DEBUG (GENERATOR): errors: #{@errors.inspect}"
    end

    # Early (nesting-only) half of --import validation - the discipline-field
    # check below needs @association_fields, which doesn't exist until
    # #resolve_fields has run, so it's split into #validate_import_fields.
    def validate_import
      @import = options[:import]
      return unless @import

      # The from-file method needs a project/discipline route context to
      # mount on - matches ImportGenerator's own supported --nesting values
      # exactly (no established import pattern for :tag/:document/:issue/
      # :none/:tagable, even in that retrofit generator). The from-project
      # (bulk copy) method is narrower still - CopyableResource's own
      # candidate-list/picker logic only knows how to resolve a source
      # discipline's own project.
      unless @nesting.in?(%i[project discipline])
        say_status :error, "--import is only supported for --nesting=project or --nesting=discipline (got #{@nesting}).", :red
        raise Thor::Error, "Aborting generator"
      end
      @bulk_copy = @nesting == :discipline
      @from_file_import = true
    end

    # An export is scoped to, and authorized against, the index's parent -
    # a project or a discipline, as with --import. --import implies
    # --export: a model loaded from a spreadsheet can be exported back to
    # one.
    def validate_export
      @export = options[:export] || @from_file_import
      return unless @export
      unless @nesting.in?(%i[project discipline])
        say_status :error, "--export is only supported for --nesting=project or --nesting=discipline (got #{@nesting}).", :red
        raise Thor::Error, "Aborting generator"
      end
    end

    # Late (field-dependent) half of --import validation, run right after
    # #resolve_fields sets @association_fields. A :project-nested model has
    # no discipline association unless one is added explicitly as a
    # :references/:belongs_to field - ImportGenerator's own
    # #validate_discipline_association requires this too, for every
    # nesting it retrofits, since the generated importer always resolves
    # and authorizes against a discipline.
    def validate_name
      # $stderr.puts "DEBUG (Generator): args #{args}"
      @namespaced = class_path.any?
      errors = []
      # $stderr.puts "DEBUG (GENERATOR): validating name: #{class_name.inspect}"
      
      if (nested_error = nested_module_error)
        errors << nested_error
      elsif @namespaced
        # Validate module exists
        paths_to_check(folder).each do |path|
          unless Dir.exist?(path)
            errors << "#{path} not found, module #{module_name} has incomplete folder structure"
          end
        end
      end

      # Validate class name format
      unless model_class_name&.match?(/^[A-Z][a-zA-Z0-9_]*$/)
        errors << "'#{model_class_name}' is not a valid Ruby class name"
      end
      
      if errors.any?
        # $stderr.puts "DEBUG (GENERATOR): validating name: errors: #{errors.inspect}"
        say_status :error, "Name validation failed:", :red
        errors.each { |error| say_status :error, "  - #{error}", :red }
        say_status :info, "Please fix the name and try again.", :yellow
        raise Thor::Error, "Aborting generator"
      else
        if @namespaced
          say_status :info, "Generating model #{model_class_name} in module #{module_name}", :green
        else
          say_status :info, "Generating model #{model_class_name} in core application", :green
        end
      end
    end

    def resolve_fields
      # Check for option to load arguments from file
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

      # :ip is syntactically valid (process_fields/VALID_FIELD_TYPES is shared
      # with the tagable generator, which does support it), but this
      # generator's own templates have no case for it - reject it here
      # rather than let it through to silently produce broken/incomplete
      # views (missing form field, misaligned index row).
      @fields.each do |field|
        next unless field[:type] == :ip
        errors << "#{field[:name]}: :ip is only supported by the tagable generator."
      end
      errors.concat(validate_unique_scopes(@fields, @nesting))
      errors.concat(validate_label_field(@fields))

      # Handle validation results
      if errors.any?
        say_status :error, "Validation errors found:", :red
        errors.each { |error| say_status :error, "  - #{error}", :red }
        say_status :info, "Please fix the errors and run again.", :yellow
          # $stderr.puts "DEBUG (GENERATOR): errors: #{errors.inspect}"
        raise Thor::Error, "Aborting generator"
      else
        say_status :info, "All #{@fields.length} fields are valid.", :green if @fields.any?
        # spit(@fields)
      end
      # Set up field sets convenience variables
      field_sets
      warn_fields_without_valid
      warn_without_label_field
      # $stderr.puts "DEBUG: GENERATOR: fields: #{@fields} \nnesting: #{@nesting}\nenum_fields: #{@enum_fields}"
    end

    def validate_import_fields
      return unless @import
      return unless @nesting == :project

      unless @association_fields.any? { |f| f[:name] == "discipline" }
        say_status :error, "--import on a --nesting=project model also needs a discipline:references field " \
          "(e.g. discipline:references:required) - the generated importer always resolves and authorizes " \
          "against a discipline, even for a project-wide import.", :red
        raise Thor::Error, "Aborting generator"
      end
    end

    def create_model_file
      # Ransack 4.x requires these as strings - a symbol silently matches
      # nothing in its whitelist check, so the condition is dropped instead
      # of raising.
      @ransack_attributes = (@searchable_fields.map { |f| f[:name].to_s } + %w[created_at updated_at]).uniq
      @ransack_associations = (@selectable_association_fields.map { |f| f[:name].to_s } ).uniq
      if @nesting.in?(%i[project discipline tag])
        @ransack_associations += [@nesting.to_s]
      end
      # Unlike ImportGenerator's own retrofit (which only ever prints this
      # as a manual-TODO suggestion - it has to intersect against a live
      # controller's existing strong params after the fact), scaffold
      # generation already knows every field's own label/requiredness up
      # front, so there's nothing to review here - write it directly.
      # Polymorphic columns are left out: they reference one specific
      # record, which neither an import nor a copy can resolve.
      @importable_attributes = (["discipline_id"] + @attribute_fields.map { |f| f[:name] } +
        @selectable_association_fields.flat_map { |f| association_columns(f[:name], false) }).uniq if @from_file_import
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
      
    def create_policy_file
      template "policy.rb.erb", File.join('app', 'policies', "#{file_path}_policy.rb")
    end
    
    def create_policy_test_file
      template "policy_test.rb.erb", File.join('test', 'policies', "#{file_path}_policy_test.rb")
    end
    
    def create_controller_file
      template "controller.rb.erb", File.join('app', 'controllers', "#{controller_file_path}_controller.rb")
    end
    
    def create_view_files
      @form_variables, @scope = set_form_variables(@nesting)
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

    def create_import_service_file
      return unless @from_file_import
      template "import_service.rb.erb", File.join('app', 'services', 'import', "#{import_key}.rb")
    end

    def create_import_view_file
      return unless @from_file_import
      template "import.html.erb", File.join('app', 'views', controller_file_path, 'import.html.erb')
    end

    def create_import_fixture_and_tests
      return unless @from_file_import
      create_file File.join('test', 'fixtures', 'files', 'import', "#{import_route_key}.csv"),
        "#{required_headers.join(',')}\n#{required_values.join(',')}\n"
      template "import_service_test.rb.erb", File.join('test', 'services', 'import', "#{import_key}_test.rb")
      template "import_controller_test.rb.erb", File.join('test', 'controllers', "#{controller_file_path}_import_test.rb")
      template "import_system_test.rb.erb", File.join('test', 'system', "#{controller_file_path}_import_system_test.rb")
    end

    def create_export_test_file
      return unless @export
      template "export_controller_test.rb.erb", File.join('test', 'controllers', "#{controller_file_path}_export_test.rb")
    end

    def register_as_exportable
      return unless @export
      register_in_exportable_registry
    end

    def edit_routes_file
      # Update config/routes.rb
      tab = "  "
      routes_file = Pathname.new(File.join(destination_root, "config", "routes.rb"))
      if File.exist?(routes_file)
        content = File.read(routes_file)
        if @nesting == :none
          insertion_pattern = /^(\s*)(# Insertion point for non-nested routes)$/
        else
          insertion_pattern = /^(\s*)(end # #{@nesting.to_s} nested routes)$/
        end
        if content.match?(insertion_pattern)
          # Route concerns defined at the top of config/routes.rb
          concerns = []
          concerns << "importable" if @from_file_import
          concerns << "exportable" if @export
          concerns << "copyable" if @bulk_copy
          concerns << "versionable" if @versioned
          concerns_option = case concerns.size
                            when 0 then ""
                            when 1 then ", concerns: :#{concerns.first}"
                            else ", concerns: %i[#{concerns.join(' ')}]"
                            end
          content.sub!(insertion_pattern) do
            # $1 is the captured indentation, $2 is the end comment line
            "#{$1}#{tab}resources :#{plural_name}#{concerns_option}\n#{$1}#{$2}"
          end
        else
          say_status :error, "#{routes_file.relative_path_from(Rails.root)}: Could not find routes section for #{@nesting.to_s}", :red
          return
        end
        
        File.write(routes_file, content) unless options[:pretend]
        say_status :update, "#{routes_file.relative_path_from(Rails.root)}: Updated with #{plural_name} resources", :green
      else
        say_status :error, "#{routes_file.relative_path_from(Rails.root)}: Not found", :red
      end
    end

    # Adds the reverse has_many to the parent model named by --nesting
    # (Project, Discipline, Tag, Document or Issue). The nesting column has a
    # foreign key, so the parent needs dependent: :destroy to be destroyable,
    # and NestedResourcesController#scope_to_parent and CopyableResource call
    # the association by the model's plural name.
    def edit_parent_model_file
      return if @nesting == :none
      parent_file = Pathname.new(File.join(destination_root, "app", "models", "#{@nesting}.rb"))
      if File.exist?(parent_file)
        content = File.read(parent_file)
        # The optional ([ \t]*\n)? captures the blank line that normally
        # separates the Associations block from the Scopes comment, if one
        # is present, so it can be reinserted after the new association
        # rather than above it - keeping the new line directly below the
        # last existing association, with the usual blank line preserved
        # immediately before the next section's comment.
        insertion_pattern = /\n([ \t]*\n)?([ \t]*)(# === Scopes ===)/
        if content.match?(insertion_pattern)
          association = if @namespaced
            "has_many :#{table_name}, class_name: \"#{class_name}\", dependent: :destroy"
          else
            "has_many :#{table_name}, dependent: :destroy"
          end
          content.sub!(insertion_pattern) do
            # $1 is the blank line (nil if there wasn't one), $2 is the
            # Scopes comment's indentation, $3 is the comment line itself.
            "\n#{$2}#{association}\n#{$1}#{$2}#{$3}"
          end
        else
          say_status :error, "#{parent_file.relative_path_from(Rails.root)}: Could not find associations section", :red
          return
        end

        File.write(parent_file, content) unless options[:pretend]
        say_status :update, "#{parent_file.relative_path_from(Rails.root)}: Added #{table_name} association", :green
      else
        say_status :error, "#{parent_file.relative_path_from(Rails.root)}: Not found", :red
      end
    end

    def update_constants
      insert_enum_constants
    end

    def add_translations
      insert_translations
    end
  end
end