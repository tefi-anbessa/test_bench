require "rails/generators/named_base"
require_relative 'shared/scaffold_helper'

module ProjectAssistant
  class ScaffoldGenerator < Rails::Generators::NamedBase
    include Rails::Generators::ResourceHelpers
    include ProjectAssistant::Shared::ScaffoldHelper
    source_root File.expand_path("scaffold/templates", __dir__)
    class_option :definition, type: :string, desc: "Fields definition file name"
    class_option :nesting, type: :string, desc: "Parent class, options: #{VALID_NESTING_OPTIONS.join(', ')} (none is default)"
    class_option :copy, type: :boolean, default: false,
      desc: "Add bulk copy-from-another-project support (see app/controllers/concerns/copyable_resource.rb) - " \
        "only supported for --nesting=discipline"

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
      # $stderr.puts "DEBUG (GENERATOR): nesting: #{@nesting.inspect} (#{@nesting.class})"
      # $stderr.puts "DEBUG (GENERATOR): errors: #{@errors.inspect}"
    end

    def validate_copy
      @copy = options[:copy]
      return unless @copy

      # CopyableResource's generic candidate-list/picker logic only knows
      # how to resolve a source discipline's own project - :project nesting
      # (and any other value) has no equivalent generic path yet.
      if @nesting != :discipline
        say_status :error, "--copy is only supported for --nesting=discipline (got #{@nesting}).", :red
        raise Thor::Error, "Aborting generator"
      end
    end

    def validate_name
      # $stderr.puts "DEBUG (Generator): args #{args}"
      @namespaced = class_path.any?
      errors = []
      # $stderr.puts "DEBUG (GENERATOR): validating name: #{class_name.inspect}"
      
      if @namespaced
        # Validate module/sub-module exists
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
      # $stderr.puts "DEBUG: GENERATOR: fields: #{@fields} \nnesting: #{@nesting}\nenum_fields: #{@enum_fields}"
    end

    def create_model_file
      # Ransack 4.x requires these as strings - a symbol silently matches
      # nothing in its whitelist check, so the condition is dropped instead
      # of raising.
      @ransack_attributes = (@searchable_fields.map { |f| f[:name].to_s } + %w[created_at updated_at]).uniq
      @ransack_associations = (@association_fields.map { |f| f[:name].to_s } ).uniq
      if @nesting.in?(%i[project discipline tag])
        @ransack_associations += [@nesting.to_s]
      end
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
          content.sub!(insertion_pattern) do
            # $1 is the captured indentation, $2 is the end comment line
            if @copy
              "#{$1}#{tab}resources :#{plural_name} do\n" \
                "#{$1}#{tab}#{tab}collection do\n" \
                "#{$1}#{tab}#{tab}#{tab}get :copy\n" \
                "#{$1}#{tab}#{tab}#{tab}post :copy, action: :create_copies\n" \
                "#{$1}#{tab}#{tab}end\n" \
                "#{$1}#{tab}end\n#{$1}#{$2}"
            else
              "#{$1}#{tab}resources :#{plural_name}\n#{$1}#{$2}"
            end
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

    # A :project-nested model has a direct belongs_to :project, with no
    # discipline involved - NestedResourcesController#scope_to_parent's
    # :project branch filters via Project's own reverse association (same
    # shape as ChangeManagement::Request's has_many :change_management_requests),
    # so Project needs one added for every new model nested this way.
    def edit_project_model_file
      return unless @nesting == :project
      project_file = Pathname.new(File.join(destination_root, "app", "models", "project.rb"))
      if File.exist?(project_file)
        content = File.read(project_file)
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
          say_status :error, "#{project_file.relative_path_from(Rails.root)}: Could not find associations section", :red
          return
        end

        File.write(project_file, content) unless options[:pretend]
        say_status :update, "#{project_file.relative_path_from(Rails.root)}: Added #{table_name} association", :green
      else
        say_status :error, "#{project_file.relative_path_from(Rails.root)}: Not found", :red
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