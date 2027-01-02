# frozen_string_literal: true
# lib/generators/project_assistant/shared/scaffold_helpers.rb
module ProjectAssistant
  module Shared
    module ScaffoldHelper
      # Constants

      # Don't edit these unless rails introduces new types.
      RAILS_FIELD_TYPES = %i[
        string text integer bigint float decimal 
        datetime timestamp time date binary boolean primary_key jsonb
      ].freeze

      # Types can be added, but you will have to write the generator and test code to implement them.
      # :ip is a plain string column backed by the shared shared/ip_rating form
      # partial (two digit selects combined into one field by the ip-rating
      # Stimulus controller) instead of a bare text field - see
      # app/views/shared/_ip_rating.html.erb. Only the tagable generator
      # actually renders it; realistically every ip field belongs to a
      # tagable instrument/electrical model. The field must be named
      # "ingress_protection" - see process_fields below - since the partial
      # itself calls object.ingress_protection, not a parameterized name.
      SPECIAL_FIELD_TYPES = %i[references belongs_to enum enum_translated ip].freeze

      # Don't edit this.
      VALID_FIELD_TYPES = (RAILS_FIELD_TYPES + SPECIAL_FIELD_TYPES).freeze

      VALID_NESTING_OPTIONS = %i[project discipline tag document issue none].freeze

      # Options can be added, but you will have to write the generator and test code to implement them.
      VALID_OPTIONS = %i[required index uniq unique valid precision scale units si step max min shared polymorphic label].freeze
      # required will add a validation to the model and a null: false in the migration.
      # index will add an index to the migration.
      # uniq or unique will add a unique index to the migration. Its value
      # is normally absent/true (plain, unscoped uniqueness), but can also
      # be an association's name, or an array of them, to scope the
      # uniqueness to those associations' columns instead (e.g.
      # unique=project, scoping uniqueness to project_id) - see
      # #unique_scope_fields and #validate_unique_scopes.
      # valid will provide the given value as a default to the test factory
      # precision and scale will provide those options to decimal and float types
      # units and si (boolean) will be used in presentation of decimal or float numbers.
      # step, max and min will be used in number fields for forms.
      # shared marks a field as reused across models rather than defined
      # fresh each time - what exactly gets shared is dispatched by type
      # (see ScaffoldHelper#shared_enum_name/#shared_label?): for :enum/
      # :enum_translated it dedupes the value set (Constants.shared_enums.<name>)
      # and the field's own attribute label together; for every other type
      # there's no value set to dedupe, so it dedupes just the label. An
      # :ip field always has its label shared regardless of this option -
      # see app/models/concerns/ingress_protected.rb.
      # polymorphic (references/belongs_to only) generates a polymorphic
      # belongs_to with _type and _id columns. The owner is set from
      # context, not chosen in the form, and has no factory default, so it
      # can't be combined with valid.
      # label (scaffold generator only, not an association) makes the field
      # the model's label, and generates long_label from it - see
      # #validate_label_field. It doesn't imply uniqueness.

      # These types (remaining after the subtraction) will include a searchable field in the index view.
      # You can tweak the list as required before generation, leave it as you found it.
      # Number fields are not really searchable for content, they generally require comparison operators. 
      # You can write your own search fields for ransack in the index view.
      SEARCHABLE_TYPES = (VALID_FIELD_TYPES - %i[
        references belongs_to integer bigint float decimal 
        datetime timestamp time date binary boolean primary_key
      ]).freeze
        
      # These types (remaining after the subtraction) will include a column in the index view.
      # The index view should only include fields that will easily tabulate.
      # You can tweak the list as required before generation, leave it as you found it.
      INDEX_TYPES = (VALID_FIELD_TYPES - %i[primary_key binary]).freeze

      # These types will generate an associated drop down card in show view.
      ASSOCIATION_TYPES = %i[references belongs_to]

      APP_DIRECTORIES = %w[controllers helpers models policies views]
      TEST_DIRECTORIES = %w[controllers factories models policies system]
      FLOAT_REGEX = /\A-?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?\z/
      INTEGER_REGEX = /\A-?\d+\z/
      IDENTIFIER_REGEX = /\A[a-z][a-z0-9_]*\z/

      private
      
        # Additional helper methods to supplement NamedBase methods
        # Comments assume name argument is "ModuleName::ClassName"
        def module_name # Equivalent to class_name without the model class part
          class_name.split("::")[0..-2].join("::")  # "ModuleName"
        end

        # Modules are one level deep: a model name is "ClassName" or
        # "ModuleName::ClassName". Returns an error message for a deeper
        # name, nil otherwise.
        def nested_module_error
          return if class_path.size <= 1

          "#{class_name}: modules can't be nested - use ModuleName::#{model_class_name}"
        end

        # The discipline name to generate into a test's setup_disciplines(name: ...)
        # call, as a Ruby source literal. A namespaced model's own module is a real
        # discipline-backing module (e.g. Electrical::) and resolves correctly at
        # generation time, the same way ControllerTestHelper#setup_controller_test
        # resolves it at runtime for genuinely namespaced models; a core model has
        # no module to infer from, so this falls back to the same "Electrical" every
        # hand-written core-model test already uses as a convenient, always-present
        # fixture discipline.
        def discipline_name_for_setup
          (@namespaced ? module_name : "Electrical").inspect
        end

        def folder
          File.join(*@class_path) # "existing_module"
        end

        def model_class_name
          class_name.split('::').last # "NewModel"
        end

        def i18n_model_scope
          @namespaced ? "#{folder}/#{singular_name}" : singular_name
        end

        def name_setup_for_test
          # Generator::NamedBase methods not available in test environment
          # @class_name examples: ModuleName::NewModel; NewModel
          @module_name = @class_name.split("::")[0..-2].join("::")  # "ModuleName"; ""
          @model_class_name = @class_name.split('::').last # "NewModel"
          @singular_name = @model_class_name.underscore # "new_model"
          @plural_name = @singular_name.pluralize # "new_models"
          @human_name = @singular_name.humanize # "New model"
          @class_path = @module_name.split('::').to_a.map(&:underscore) # ["existing_module"]; []
          @namespaced = @class_path.any?
          @table_name = [*@class_path, @singular_name.pluralize].join"_" # "existing_module_new_models"; "new_models"
          @singular_table_name = @table_name.singularize # "existing_module_new_model"; "new_model"
          @folder = File.join(*@class_path) # "existing_module"; ""
          # @i18n_scope mimics NamedBased but is inaptly named. It is used for Constants.
          @i18n_scope = [*@class_path, @singular_name].join('.') # "existing_module.new_model"; "new_model"
          # @i18n_model_scope actually matches the keys required for activerecord translations.
          @i18n_model_scope = @namespaced ? "#{@folder}/#{@singular_name}" : @singular_name # "existing_module/new_model"; "new_model"
        end
      
        # Helper methods for path generation
        def i18n_views_insertion_point
          if @namespaced
            "#{class_path[-1]}:"
          else
            class_name.underscore
          end
        end

        def index_path(nesting)
          case nesting
          when :tagable
            "discipline_tagables_path(@discipline, tagable_type: '#{class_name}')"
          when :none
            "#{table_name}_path"
          else
            "#{nesting.to_s}_#{table_name}_path(@#{nesting.to_s})"
          end
        end

        def new_path(nesting)
          case nesting
          when :tagable
            # Generic, shared route (see index_path's :tagable case for
            # the same pattern) - there's no per-type route since the
            # "retire per-type tagable routes" refactor.
            "new_discipline_tagable_path(@discipline, tagable_type: '#{class_name}')"
          when :none
            "new_#{singular_table_name}_path"
          else
            "new_#{nesting.to_s}_#{singular_table_name}_path(@#{nesting.to_s})"
          end
        end

        def new_build(nesting)
          case nesting
          when :tagable
            # Used for the nav_button's record: (labeling/path purposes
            # only - the actual policy check target for tagable models is
            # a new Tag, hardcoded separately in index.html.erb, since
            # every tagable type shares the generic tags association).
            # See app/views/electrical/switchboards/index.html.erb for
            # the same pattern in a real, working view.
            "#{class_name}.new"
          when :none
            "#{class_name}.new"
          else
            "@#{nesting.to_s}.#{table_name}.build"
          end
        end

        # Single-copy pre-fill link from a record's own show page (see
        # NestedResourcesController#copy_from_source_resource) - rendered
        # unconditionally for :project/:discipline nesting (see
        # views/show.html.erb), so no :tagable/:none case is needed here
        # (unlike new_path/new_build above).
        def copy_from_path(nesting)
          "new_#{nesting}_#{singular_table_name}_path(@#{nesting}, copy_from_id: @#{singular_name}.id)"
        end

        # Bulk-copy entry point link from the index page.
        def copy_index_path(nesting)
          "copy_#{nesting}_#{table_name}_path(@#{nesting})"
        end

        # From-file import entry point link from the index page - only
        # generated when @from_file_import is set, which
        # ScaffoldGenerator#validate_import restricts to :project/:discipline
        # nesting (matching ImportGenerator's own supported route contexts).
        def import_index_path(nesting)
          "import_#{nesting}_#{table_name}_path(@#{nesting})"
        end

        # Matches ProjectAssistant::Shared::ImportHelper's own
        # import_key_for(model_class)/import_route_key_for(model_class) -
        # computed from the class/table name directly, since model_class
        # doesn't exist yet at scaffold-generation time (no live reflection
        # possible). table_name is already the fully-qualified, namespaced,
        # underscored form (e.g. "electrical_motors"), matching
        # model_name.route_key for every model in this app's own naming
        # convention - confirmed via #index_path/#copy_index_path already
        # relying on the same assumption.
        def import_key
          class_name.underscore.pluralize
        end

        # The group-by columns of a generated export: every association but
        # a polymorphic one, whose values come from more than one model.
        def export_group_by_fields
          @association_fields.reject { |field| polymorphic?(field) }
        end

        # The index's spreadsheet export route, for the export_button's
        # path_for lambda (group_by is the lambda's own argument).
        def export_index_path(nesting)
          "export_#{nesting}_#{table_name}_path(@#{nesting}, q: params[:q]&.to_unsafe_h, group_by: group_by, format: :xlsx)"
        end

        # Registers class_name in config/constants/exportable.yml - the
        # registry DataSnapshotSource#content_model's inclusion validation
        # reads via Constants.exportable (see app/models/data_snapshot_source.rb)
        # to know every model a Document's snapshots can be drawn from. A
        # namespaced model goes directly under its module's comment; a core
        # one under the "# Core" comment. Either comment is added at the end
        # if missing.
        def register_in_exportable_registry
          registry_file = Pathname.new(File.join(destination_root, "config", "constants", "exportable.yml"))
          unless File.exist?(registry_file)
            say_status :error, "#{registry_file.relative_path_from(Rails.root)}: Not found", :red
            return
          end
          content = File.read(registry_file)
          entry_pattern = /^[ \t]*-[ \t]*#{Regexp.escape(class_name)}[ \t]*$/
          if content.match?(entry_pattern)
            say_status :info, "#{registry_file.relative_path_from(Rails.root)}: #{class_name} already registered", :yellow
            return
          end
          lines = content.sub(/\n*\z/, "\n").lines
          group_comment = class_path.any? ? "# #{module_name}" : "# Core"
          group_index = if class_path.any?
            lines.index { |line| line.strip == group_comment }
          else
            lines.index { |line| line.strip.start_with?(group_comment) }
          end
          entry = "  - #{class_name}\n"
          if group_index
            lines.insert(group_index + 1, entry)
          else
            lines << "  #{group_comment}\n" << entry
          end
          File.write(registry_file, lines.join) unless options[:pretend]
          say_status :update, "#{registry_file.relative_path_from(Rails.root)}: Registered #{class_name} as exportable", :green
        end

        def import_route_key
          table_name
        end

        # The has_many association on Discipline this model's own
        # discipline association resolves through, for the generated
        # importer's #authorize! (see import/templates/service.rb.erb).
        # Always table_name, by this app's own has_many-naming convention
        # (confirmed against every existing discipline has_many, e.g.
        # Discipline#cable_types) - ScaffoldGenerator doesn't add this
        # has_many to discipline.rb itself (a pre-existing gap, not
        # introduced here - see Discipline's own model file), so this is
        # only correct once that association is added by hand.
        def discipline_association_name
          table_name
        end

        def policy_class_name
          "::#{class_name}Policy"
        end

        def model_namespaced?
          @namespaced
        end

        # In-memory equivalent of ImportHelper#import_column_stub_for -
        # that method reflects on model_class.columns, which don't exist
        # yet at scaffold-generation time (no migration has run). Derived
        # from @attribute_fields instead (association/FK fields are never
        # part of a plain column_definitions stub - see
        # ImportHelper#import_column_stub_for's own exclusion).
        def column_stub
          @attribute_fields.map do |f|
            { key: f[:name].to_sym, label: f[:name].humanize, required: f[:options][:required] == true, type: f[:type],
              valid: f.dig(:options, :valid) || (f.dig(:options, :keys)&.first if f[:type].in?(%i[enum enum_translated])) }
          end
        end

        # In-memory equivalent of ImportHelper#import_non_discipline_fks_for -
        # every association field's own FK column, flagged as a manual TODO
        # the same way retrofit's own importer leaves them (see
        # import/templates/service.rb.erb's own REVIEW REQUIRED comment).
        def non_discipline_fks
          @association_fields.flat_map { |f| association_columns(f[:name], polymorphic?(f)) }
        end

        # === Polymorphic associations - shared by the scaffold and tagable
        # templates, add_field and remove_field.

        def polymorphic?(field)
          field.dig(:options, :polymorphic) == true
        end

        # The columns an association stores: <name>_type and <name>_id for a
        # polymorphic one, <name>_id otherwise.
        def association_columns(name, polymorphic)
          polymorphic ? ["#{name}_type", "#{name}_id"] : ["#{name}_id"]
        end

        # Options for t.references/add_reference/remove_reference. A
        # polymorphic reference can't have a foreign key constraint.
        # unique: true makes the reference's own index unique - for an
        # unscoped unique association. A scoped one keeps the plain index
        # and gets a separate composite unique index.
        def reference_options(polymorphic, unique: false)
          return "polymorphic: true, index: true" if polymorphic
          unique ? "foreign_key: true, index: { unique: true }" : "foreign_key: true"
        end

        # Whether a unique association field's uniqueness is carried by its
        # own reference index (unscoped) rather than a composite add_index.
        def unique_reference_index?(field)
          field_unique?(field) && unique_scope_fields(field).empty?
        end

        # Everything after "belongs_to :name" on the model's belongs_to line.
        def belongs_to_options(polymorphic:, required:)
          "#{", polymorphic: true" if polymorphic}#{", optional: true" unless required}"
        end

        # Plain column header for a polymorphic association - ransack can't
        # join one without its type, so it has no sort_link.
        def polymorphic_header_cell(name)
          "<th scope=\"col\"><%= #{class_name}.human_attribute_name(:#{name}) %></th>"
        end

        def required_column_stub
          column_stub.select { |c| c[:required] }.presence || column_stub
        end

        def required_headers
          required_column_stub.map { |c| c[:label] }
        end

        # Each field's valid= value, or an enum's first key, as the factory
        # uses; otherwise a placeholder. A jsonb value is JSON text, an empty
        # object without a valid= value. No live model_class to check a
        # LengthValidator against (see ImportGenerator#required_values).
        def required_values
          required_column_stub.map do |c|
            if c[:type] == :jsonb
              (c[:valid] || {}).to_json
            else
              c[:valid].presence&.to_s || "Sample value"
            end
          end
        end

        # required_values as a CSV line, for a fixture file or - through
        # ruby_string_content - a CSV string in a generated test.
        def required_csv_line
          csv_line(required_values)
        end

        def required_mapping
          required_headers.zip(required_column_stub.map { |c| c[:key].to_s }).to_h
        end

        # Fully-qualified plural class name, e.g. "Electrical::Motors" -
        # same reasoning as ImportGenerator's own method of this name (see
        # its own comment): reused verbatim by the shared import test
        # templates (source_paths-reused from ImportGenerator, not
        # duplicated - see ScaffoldGenerator.source_paths).
        def full_plural_class_name
          class_name.pluralize
        end

        def policy_resource_class
          case @nesting
          when :project
            "ProjectResourcePolicy"
          when :discipline, :tag, :document, :issue
            "DisciplineResourcePolicy"
          when :none
            "ApplicationPolicy"
          end
        end

        def controller_mixin
          case @nesting
          when :tagable
            "TagablesController"
          when :none
            ""
          else
            "NestedResourcesController"
          end
        end

        def paths_to_check(parent)
          [
          # App directories
          *APP_DIRECTORIES.map { |dir| File.join(destination_root, "app", dir, parent) },
          # Test directories
          *TEST_DIRECTORIES.map { |dir| File.join(destination_root, "test", dir, parent) },
          # Locales
          File.join(destination_root, "config", "locales", parent)
          ]
        end

        def prepare_cli(input_args)
          # Split the argument into parts. The cli cannot accept ':' separators in options, 
          # ':' can only be used to separate name, type, and options.
          @input_fields = input_args.map do |arg|
            name, type, *opts = arg.split(':')
              # $stderr.puts "DEBUG (HELPER): cli opts: #{opts.inspect}"

            options = opts.to_h do |opt|
              key, value = opt.split('=', 2)

              [key.to_sym, value.nil? ? true : value]
            end

            { name:, type:, options: }
          end
        end
        
        # Convert YAML format to array of { name: type: options: }
        def load_definition(name)
          # `name` comes straight from the --definition CLI option. Without this
          # check it is interpolated unsanitized into a file path below, so a
          # value such as "../../../../etc/passwd" (or any other path containing
          # a separator) would walk outside definitions/ entirely. Restricting it
          # to a bare filename-safe token keeps every definition load confined to
          # that directory.
          unless name.match?(/\A[\w-]+\z/)
            say_status :error, "#{name.inspect}: invalid definition file name", :red
            raise Thor::Error, "Aborting generator"
          end

          path_yml = Rails.root.join("lib/generators/project_assistant/scaffold/definitions/#{name}.yml")
          path_rb  = Rails.root.join("lib/generators/project_assistant/scaffold/definitions/#{name}.rb")

          if File.exist?(path_yml)
              # $stderr.puts "DEBUG (HELPER): reading file: #{path_yml.inspect}"
            data = YAML.load_file(path_yml).deep_symbolize_keys
              # $stderr.puts "DEBUG (HELPER): normalizing data: #{data.inspect}"
            normalize_fields(data)
          elsif File.exist?(path_rb)
            data = parse_ruby_literal(path_rb)
            normalize_fields(data)
          else
            say_status :error, "#{path_yml}: Could not find definition file", :red
            raise Thor::Error, "Aborting generator"
          end
        end

        # A definition file's .rb format is read for its data only - the file is
        # expected to contain nothing but a single Hash literal, same shape as the
        # .yml format. The file's parse tree is walked rather than evaluated, so
        # only literal nodes (Hash, Array, String, Symbol, number, true/false/nil)
        # are accepted; a method call, constant reference, interpolated string, or
        # anything else that would require actually running code raises instead of
        # executing.
        DefinitionNotLiteralError = Class.new(StandardError)
        private_constant :DefinitionNotLiteralError

        def parse_ruby_literal(path)
          source = File.read(path)
          root = RubyVM::AbstractSyntaxTree.parse(source).children.last

          unless root.type == :HASH
            raise DefinitionNotLiteralError, "definition file must contain a single Hash literal"
          end

          literal_node_value(root)
        rescue SyntaxError => e
          say_status :error, "#{path}: invalid Ruby syntax in definition file (#{e.message})", :red
          raise Thor::Error, "Aborting generator"
        rescue DefinitionNotLiteralError => e
          say_status :error, "#{path}: #{e.message}", :red
          raise Thor::Error, "Aborting generator"
        end

        # Recursively turns an AbstractSyntaxTree node into the plain Ruby value
        # it's a literal for, raising for any node that isn't a literal (so
        # nothing in the file ever actually runs).
        def literal_node_value(node)
          case node.type
          when :HASH
            literal_list_elements(node.children[0]).each_slice(2).to_h { |k, v| [literal_node_value(k), literal_node_value(v)] }
          when :LIST
            literal_list_elements(node).map { |element| literal_node_value(element) }
          when :ZLIST
            []
          when :LIT, :STR
            node.children[0]
          when :TRUE
            true
          when :FALSE
            false
          when :NIL
            nil
          else
            raise DefinitionNotLiteralError, "unsupported expression `#{node.type}` on line #{node.first_lineno} - only a literal Hash/Array/String/Symbol/number/boolean/nil is allowed"
          end
        end

        # A LIST node's children are the list's elements followed by a trailing
        # Ruby `nil` marking the end of the list - not an AST node, so it must be
        # dropped before recursing, as opposed to an element that is itself a
        # literal `nil` (which shows up as a `NIL` node, not a bare nil).
        def literal_list_elements(list_node)
          return [] if list_node.nil?

          elements = list_node.children
          elements = elements[0..-2] if elements.last.nil?
          elements
        end

        def normalize_fields(hash)
          hash.map do |name, attrs|
            {
              name: name.to_s,
              type: attrs[:type],
              options: attrs.except(:type)
            }
          end
        end

        # Debug helper
        def spit(fields)
          cl = +""
          fields.each do |field|
            options = +""
            field[:options].each do |key, value|
              options << ":#{key}=#{value}"
            end
            cl << ("#{field[:name]}:#{field[:type]}#{options} ")
          end
          $stderr.puts cl.inspect
        end
        
        # Test field arguments for validity
        def process_fields(inputs)
          errors = []
          valid_fields = []
            # $stderr.puts "DEBUG (HELPER): input_fields: #{@input_fields.inspect}"
          
          inputs.each do |field|
            @valid = true
            field => { name:, type:, options: }
              # $stderr.puts "DEBUG (HELPER): field name: #{name.inspect},  type: #{type.inspect}, options: #{options.inspect}"
            begin
              # Validate field name
              
              unless name&.match?(IDENTIFIER_REGEX)
                errors << "#{name}: invalid field name. Must be a valid Ruby identifier."
                @valid = false
              end
              
              # Validate field type (no defaults)
              if type.nil?
                errors << "#{name}: missing field type. Please specify a valid type."
                @valid = false
              else
                type = type.to_sym
                unless VALID_FIELD_TYPES.include?(type)
                  errors << "#{name}: unknown field type #{type}. Valid types are: #{VALID_FIELD_TYPES.join(', ')}."
                  @valid = false
                end

                # The shared/ip_rating partial calls object.ingress_protection
                # directly, not a parameterized attribute name, so a :ip field
                # can't be called anything else.
                if type == :ip && name != "ingress_protection"
                  errors << "#{name}: a :ip field must be named ingress_protection."
                  @valid = false
                end
              end

              # Validate options
              options.each do |key, value|
                # $stderr.puts "DEBUG (HELPER): checking option: key: #{key.inspect}, value: #{value.inspect}"
                case key
                when :required, :index
                  value, error = coerce(value, :boolean)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    # clear flag
                    @valid = false
                    next
                  end
                  options[key] = value

                when :uniq, :unique
                  value, error = coerce(value, :boolean)
                  if error
                    scope_fields = coerce_array(value)
                    if scope_fields.present? && scope_fields.all? { |s| s.to_s.match?(IDENTIFIER_REGEX) }
                      value = scope_fields.map(&:to_sym)
                    else
                      errors << "#{name} option #{key}: must be true/false, an association name, or an " \
                        "array of association names (each a valid identifier)"
                      # clear flag
                      @valid = false
                      next
                    end
                  end
                  options[key] = value

                when :valid
                  value, error = coerce(value, type)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    # clear flag
                    @valid = false
                    next
                  end
                  options[key] = value

                when :keys
                  key_list = coerce_array(value)
                  unless key_list.is_a?(Array)
                    errors << "Key list for #{name} #{type} could not be formed into a valid array." 
                    # clear flag
                    @valid = false
                    next
                  end
                  key_list.each do |enum_key|
                    unless enum_key.to_s.match?(IDENTIFIER_REGEX)
                      errors << "#{name}: Invalid enum key #{enum_key}, must be valid ruby identifier."
                      # clear flag
                    @valid = false
                    end
                  end
                  options[key] = key_list

                when :shared
                  # Valid for every field type - what it actually shares is
                  # dispatched by type elsewhere (shared_enum_name,
                  # shared_label?), not gated here.
                  value, error = coerce(value, :boolean)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    @valid = false
                    next
                  end
                  options[key] = value

                when :label
                  if ASSOCIATION_TYPES.include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}."
                    @valid = false
                  end
                  value, error = coerce(value, :boolean)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    @valid = false
                    next
                  end
                  options[key] = value

                when :polymorphic
                  unless ASSOCIATION_TYPES.include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}."
                    @valid = false
                  end
                  value, error = coerce(value, :boolean)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    @valid = false
                    next
                  end
                  options[key] = value

                when :precision, :scale
                  unless %i[decimal float].include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}."
                    # clear flag
                    @valid = false
                  end
                  value, error = coerce(value, :integer)
                  if error
                    errors << "#{name} option #{key}: #{key} value must be :integer."
                    # clear flag
                    @valid = false
                    next
                  end
                  options[key] = value

                when :units
                  unless %i[decimal float].include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}" 
                    # clear flag
                    @valid = false
                  end
                  value, error = coerce(value, :string)
                  options[key] = value

                when :si
                  unless %i[decimal float].include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}" 
                    # clear flag
                    @valid = false
                  end
                  value, error = coerce(value, :boolean)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    # clear flag
                    @valid = false
                    next
                  end
                  options[key] = value

                when :step
                  unless %i[decimal float integer bigint].include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}" 
                    # clear flag
                    @valid = false
                    next
                  end
                  if value.to_s.casecmp?("any")
                    options[key] = "any"
                    next
                  end
                  value, error = coerce(value, :decimal)
                  if error
                    errors << "#{name} option #{key}: #{error}"
                    # clear flag
                    @valid = false
                    next
                  end
                  options[key] = number_literal(value)

                when :max, :min
                  unless %i[decimal float integer bigint].include?(type)
                    errors << "#{name}: #{key} is not a valid option for #{type}"
                    # clear flag
                    @valid = false
                    next
                  end
                  value, error = coerce(value, :decimal)
                  if error || (%i[integer bigint].include?(type) && !value.frac.zero?)
                    errors << "#{name} option #{key}: must be a number valid for #{type}."
                    # clear flag
                    @valid = false
                    next
                  end
                  options[key] = number_literal(value)
                else
                  errors << "#{name} option #{key}: not a valid option"
                  # clear flag
                  @valid = false
                  next
                end
              end

              # A number field without a step only accepts whole numbers, so
              # when no step is given, a decimal's comes from its scale and a
              # float (which has no scale) accepts any value.
              if type == :decimal && !options.key?(:step)
                if options[:scale].is_a?(Integer)
                  options[:step] = number_literal(BigDecimal(10)**-options[:scale])
                elsif !options.key?(:scale)
                  errors << "#{name}: a decimal field needs :step, or :scale to derive it from."
                  @valid = false
                end
              end
              options[:step] = "any" if type == :float && !options.key?(:step)

              # The form rejects a value outside min..max, so the factory's
              # valid value must fall inside it too.
              min, max = options.values_at(:min, :max)
              if min.is_a?(Numeric) && max.is_a?(Numeric) && min > max
                errors << "#{name}: min can't be greater than max."
                @valid = false
              end
              valid = options[:valid]
              if valid.is_a?(Numeric) && ((min.is_a?(Numeric) && valid < min) || (max.is_a?(Numeric) && valid > max))
                errors << "#{name}: valid must be between min and max."
                @valid = false
              end

              if options[:polymorphic] == true && (options.key?(:valid) || field_unique?({ options: }))
                errors << "#{name}: polymorphic can't be combined with valid or unique."
                @valid = false
              end

              if @valid
                valid_fields << { name:, type:, options: }
                  # $stderr.puts "DEBUG (HELPER): valid field: name: #{name.inspect},  type: #{type.inspect}, options: #{options.inspect}"
              end
            rescue ArgumentError => e
              errors << "Invalid attribute: #{arg} - #{e.message}"
            end
          end
          [valid_fields, errors]
        end

        # A numeric step, max or min as the generated views write it (via
        # #inspect): 10 or 0.01, not BigDecimal's 0.1e-1.
        def number_literal(value)
          value.frac.zero? ? value.to_i : value.to_f
        end

        def coerce(value, type)
          # A jsonb field's valid: must be an object or array, the only
          # values its model accepts (see JsonbTextInput). A definition
          # file gives the structure itself; the CLI gives JSON text, which
          # is parsed (its ':' separators rule out an object there, so in
          # practice an array, e.g. valid=["a","b"]). It's kept structured
          # rather than flattened by #to_s below.
          if type == :jsonb
            value = JSON.parse(value) if value.is_a?(String)
            return [value, "Invalid jsonb value: #{value.inspect} - must be a JSON object or array"] unless value.is_a?(Hash) || value.is_a?(Array)

            # NaN/Infinity inside the structure don't raise from #to_json -
            # ActiveSupport's Float JSON encoding silently turns them into
            # null instead - so they're checked for separately.
            return [value, "Invalid jsonb value: #{value.inspect}"] if non_finite_float?(value)

            begin
              value.to_json
            rescue StandardError, SystemStackError
              return [value, "Invalid jsonb value: #{value.inspect}"]
            end
            return [value, nil]
          end

          str = value.to_s

          coerced =
            case type
            when :integer
              raise ArgumentError unless str.match?(INTEGER_REGEX)
              Integer(str)

            when :float
              raise ArgumentError unless str.match?(FLOAT_REGEX)
              Float(str)

            when :decimal
              raise ArgumentError unless str.match?(FLOAT_REGEX)
              BigDecimal(str)

            when :boolean
              case str.downcase
              when 'true', '1'  then true
              when 'false', '0' then false
              else
                raise ArgumentError
              end

            else
              str
            end

          [coerced, nil]

        rescue ArgumentError, TypeError, JSON::ParserError
          [value, "Invalid #{type} value: #{value.inspect}"]
        end

        def non_finite_float?(value)
          case value
          when Float then !value.finite?
          when Hash then value.values.any? { |item| non_finite_float?(item) }
          when Array then value.any? { |item| non_finite_float?(item) }
          else false
          end
        end

        def coerce_array(value)
          return value if value.is_a?(Array)

          str = value.to_s.strip

          if str.start_with?("[") && str.end_with?("]")
            str[1..-2].split(",").map(&:strip)
          else
            str.split(",").map(&:strip)
          end
        end

        # A unique/uniq option's value, once process_fields has coerced it,
        # is either a plain boolean (true: unscoped uniqueness) or an Array
        # of association names to scope it to (e.g. unique=project
        # normalizes to [:project]). This always returns that array, empty
        # for the unscoped case, so migration/model/test/removal code only
        # ever has one shape to deal with.
        def unique_scope_fields(field)
          value = field[:options][:unique] || field[:options][:uniq]
          value.is_a?(Array) ? value.map(&:to_sym) : []
        end

        def field_unique?(field)
          value = field[:options][:unique] || field[:options][:uniq]
          value == true || value.is_a?(Array)
        end

        # The field's own name, if :shared marks it as a shared enum, or nil
        # for an ordinary (non-shared) field. :shared is a boolean, not an
        # alias - a shared enum always lives under its field's own name
        # (Constants.shared_enums.<field_name>), never a different one. Giving the
        # same value set a second, differently-named field means defining
        # that field as its own shared enum instead (two separate
        # Constants.shared_enums entries with identical keys) - human_enum_name
        # has no path to a value set filed under a different name, and
        # enum_translation_key's own translated-value lookups would break.
        def shared_enum_name(field)
          field[:name].to_sym if field[:options][:shared] && field[:type].in?(%i[enum enum_translated])
        end

        # The constants file holding enums shared by more than one model,
        # under its top-level shared_enums: key (Constants.shared_enums).
        def shared_enums_constants_path
          Pathname.new(File.join(destination_root, "config", "constants", "shared_enums.yml"))
        end

        # Whether Constants.shared_enums.<name> already exists - i.e. whether a
        # :shared field is reusing an existing shared enum (true) or
        # defining a new one for the first time (false). Reads
        # shared_enums.yml's own text at destination_root directly, rather
        # than the live Constants object - Constants is loaded once from
        # this app's own real config/constants files, which is a different
        # tree from a generator test's sandboxed destination_root, and
        # would never see a test fixture's shared enum names.
        def shared_enum_defined?(name)
          shared_file = shared_enums_constants_path
          return false unless File.exist?(shared_file)
          content = File.read(shared_file)
          match = content.match(/^shared_enums:[ \t]*\n/)
          return false unless match
          block_end = block_end_offset(content, after_index: match.end(0), indent: "")
          content[match.end(0)...block_end].match?(/^[ \t]+#{Regexp.escape(name.to_s)}:[ \t]*\n/)
        end

        # Whether a field's own attribute label is shared across every
        # model that has it, via the top-level attributes.<field_name>
        # locale fallback ActiveModel::Translation#human_attribute_name
        # already resolves (see app/models/concerns/ingress_protected.rb)
        # - rather than a per-model entry. An :ip field is always shared
        # this way (ingress_protection never has a legitimate
        # model-specific label); any other field opts in with shared: true
        # - for an :enum/:enum_translated field that's the same option
        # that shares its value set (see shared_enum_name), since the
        # label text is always just the field's own name humanized, so a
        # shared enum's label was always going to be identical across
        # every model that reuses it - there's nothing a separate option
        # would actually let you choose differently.
        def shared_label?(field)
          field[:type] == :ip || field[:options][:shared]
        end

        # Fields whose label is written into this model's own locale
        # section as normal (see insert_translations) - i.e. every field
        # except the shared-label ones.
        def own_label_fields
          @fields.reject { |field| shared_label?(field) }
        end

        # Whether the given field name already has a top-level
        # attributes.<name> key (a sibling of activerecord:, not nested
        # under it) in English's core models.yml - i.e. whether a
        # shared_label field is reusing an existing shared label (true)
        # or defining one for the first time (false). Reads the file's
        # own text at destination_root, same reasoning as
        # shared_enum_defined? - and, like that method, only ever checks
        # English, since this namespace isn't per-locale in concept.
        def shared_label_defined?(name)
          core_models_file = Pathname.new(File.join(destination_root, "config", "locales", "core", "en", "en.models.yml"))
          return false unless File.exist?(core_models_file)
          content = File.read(core_models_file)
          # The top-level attributes: key sits one level under the locale
          # root (e.g. "  attributes:"), not at column 0 - captured so
          # block_end_offset knows the right indent to stop at, same as
          # shared_enum_defined?'s own enums_match[1] capture.
          match = content.match(/^([ \t]*)attributes:[ \t]*\n/)
          return false unless match
          block_end = block_end_offset(content, after_index: match.end(0), indent: match[1])
          # Unlike shared_enum_defined?'s own keys (block headers with
          # nothing else on the line), a shared label line carries an
          # inline string value (e.g. `ingress_protection: "..."`), so the
          # match can't anchor to end-of-line right after the colon.
          content[match.end(0)...block_end].match?(/^[ \t]+#{Regexp.escape(name.to_s)}:/)
        end

        # Memoized for the same reason as new_shared_enum_fields - computed
        # once, from the state before this run touched anything.
        def new_shared_label_fields
          @new_shared_label_fields ||= @fields.select { |field| shared_label?(field) && !shared_label_defined?(field[:name]) }
        end

        # An existing shared enum's keys, read the same way
        # shared_enum_defined? does - from shared_enums.yml's own text at
        # destination_root, not the live Constants object (same reason).
        # Only meaningful when shared_enum_defined?(name) is true.
        def shared_enum_keys(name)
          shared_file = shared_enums_constants_path
          return [] unless File.exist?(shared_file)
          content = File.read(shared_file)
          enums_match = content.match(/^shared_enums:[ \t]*\n/)
          return [] unless enums_match
          name_match = content.match(/^([ \t]+)#{Regexp.escape(name.to_s)}:[ \t]*\n/, enums_match.end(0))
          return [] unless name_match
          block_end = block_end_offset(content, after_index: name_match.end(0), indent: name_match[1])
          content[name_match.end(0)...block_end].scan(/^[ \t]+(\w+):/).flatten
        end

        # The Constants path for a field's enum keys - Constants.shared_enums.<name>
        # for a shared field, Constants.<i18n_scope>.<field_name> otherwise
        # (the per-model convention). Used by both the model
        # templates (scaffold and tagable share this) and the touchpoints
        # that insert/validate against it.
        def enum_constant_path(field, i18n_scope)
          name = shared_enum_name(field)
          name ? "shared_enums.#{name}" : "#{i18n_scope}.#{field[:name]}"
        end

        # The model test's test_enum_field call for an enum field. A shared
        # enum's keys aren't under the model's own constants key, so the
        # call names their path.
        def enum_field_test_call(field)
          name = shared_enum_name(field)
          path = name ? %(, constants_path: "shared_enums.#{name}") : ""
          "test_enum_field(:#{field[:name]}, prefix: true#{path})"
        end

        # The migration/removal column set for a unique field: each scope
        # association's foreign key column, followed by the field's own
        # column - its foreign key for an association.
        def unique_index_columns(field_name, scope_fields, association: false)
          scope_fields.map { |scope| "#{scope}_id" } + [association ? "#{field_name}_id" : field_name.to_s]
        end

        # The model-side uniqueness validation clause for a unique field.
        def uniqueness_clause(scope_fields)
          case scope_fields.size
          when 0 then "uniqueness: true"
          when 1 then "uniqueness: { scope: :#{scope_fields.first}_id }"
          else "uniqueness: { scope: [#{scope_fields.map { |s| ":#{s}_id" }.join(', ')}] }"
          end
        end

        # The test_unique_fields(...) call's argument list (see
        # ModelTestMacros#test_unique_fields): a bare :field symbol for an
        # unscoped unique field, or a field: [:scope, ...] keyword pair for
        # a scoped one. Unscoped fields are always ordered first - Ruby
        # doesn't allow a positional argument after a keyword one in the
        # same call, regardless of the fields' own declaration order.
        def unique_test_macro_args(unique_fields)
          unscoped, scoped = unique_fields.partition { |field| unique_scope_fields(field).empty? }
          unscoped.map { |field| ":#{field[:name]}" } +
            scoped.map { |field| "#{field[:name]}: [#{unique_scope_fields(field).map { |s| ":#{s}" }.join(', ')}]" }
        end

        # A unique field's scope name must resolve directly - either
        # another field in this same list that's a :references/:belongs_to
        # association with that name, or the model's own --nesting
        # association. Deliberately no transitive belongs_to chains (e.g.
        # nesting: discipline does not imply discipline's own project) -
        # too complex for the generator to resolve safely; hand-edit the
        # generated code for a case like that. :tagable nesting (fixed,
        # not a real association name) never contributes an implicit
        # target either.
        # At most one field can be the label. None is allowed, with a
        # warning (see #warn_without_label_field): the model then has no
        # label or long_label, and the first page that needs them raises
        # NoMethodError.
        def validate_label_field(fields)
          label_fields = fields.select { |field| field[:options][:label] == true }
          return [] if label_fields.size <= 1
          ["Only one field can have the label option - found #{label_fields.map { |field| field[:name] }.join(', ')}."]
        end

        # Rejects the label option, for generators that don't generate a
        # label method (tagables get theirs from the tag).
        def reject_label_option(fields, generator_name)
          fields.select { |field| field[:options].key?(:label) }
            .map { |field| "#{field[:name]}: the label option isn't supported by the #{generator_name} generator." }
        end

        def warn_without_label_field
          return if @label_field
          say_status :warning, "No field has the label option, so label and long_label aren't generated. " \
            "Define them in the model - the generated views call both.", :yellow
        end

        def validate_unique_scopes(fields, nesting)
          errors = []
          association_names = fields.select { |f| ASSOCIATION_TYPES.include?(f[:type]) }.map { |f| f[:name].to_sym }
          valid_targets = association_names + (nesting.in?(%i[none tagable]) ? [] : [nesting])

          fields.each do |field|
            (unique_scope_fields(field) - valid_targets).each do |bad_scope|
              errors << "#{field[:name]} option unique: #{bad_scope} is not an association on this model or " \
                "its --nesting - add it as a :references/:belongs_to field, or use the matching --nesting value."
            end
          end
          errors
        end

        # Warns about attribute fields the generated factory will leave nil:
        # no :valid value, not an enum (defaults to its first key) and not
        # unique (defaults to a sequence). Tests comparing such a field
        # compare nil with nil, which proves nothing.
        # Also warns about required polymorphic associations, which the
        # factory can't default, so generated tests fail until an owner is set.
        def warn_fields_without_valid
          names = @attribute_fields.reject do |field|
            field[:options].key?(:valid) || field[:type].in?(%i[enum enum_translated]) || field_unique?(field)
          end.map { |field| field[:name] }
          if names.any?
            say_status :warning, "No :valid value for #{names.join(', ')} - the factory will default these to nil. " \
              "Add a :valid value, or a factory default after generation, so tests don't compare nil with nil.", :yellow
          end
          owners = (@polymorphic_fields & @required_fields).map { |field| field[:name] }
          return if owners.empty?
          say_status :warning, "No factory default for polymorphic #{owners.join(', ')} - add an owner to the factory " \
            "after generation, or generated tests will fail validation.", :yellow
        end

        def field_sets
          @index_fields = @fields.select { |field| INDEX_TYPES.include?(field[:type]) }
          @searchable_fields = @fields.select { |field| SEARCHABLE_TYPES.include?(field[:type]) }
          @association_fields = @fields.select { |field| ASSOCIATION_TYPES.include?(field[:type]) }
          @polymorphic_fields = @association_fields.select { |field| polymorphic?(field) }
          # Associations chosen from a select in the form - a polymorphic
          # owner is set from context instead.
          @selectable_association_fields = @association_fields - @polymorphic_fields
          @attribute_fields = @fields - @association_fields
          @required_fields = @fields.select { |field| field[:options][:required] == true }
          @enum_fields = @fields.select { |field| field[:type].in?(%i[enum enum_translated]) }
          @ip_fields = @fields.select { |field| field[:type] == :ip }
          @unique_fields = @fields.select { |field| field_unique?(field) }
          @label_field = @fields.find { |field| field[:options][:label] == true }
          @form_field_names = (@fields - @polymorphic_fields).map { |field| field[:name].to_sym }
          @index_field_names = @index_fields.map { |field| "#{field[:name]}" } 
          @searchable_field_names = @searchable_fields.map { |field| "#{field[:name]}" } 
          @attribute_names = @attribute_fields.map { |field| "#{field[:name]}" } 
          @association_names = @association_fields.map { |field| "#{field[:name]}" } 
          # Polymorphic fields aren't permitted: they have no form input, and a
          # posted _type/_id pair could point the record at any table's rows.
          # The owner is set in code.
          @params = (@attribute_fields.map { |field| ":#{field[:name]}" } +
                @selectable_association_fields.map { |field| ":#{field[:name]}_id" }).join(', ')
        end

        # Set variables for new and edit templates to pass into form
        def set_form_variables(nesting)
          form_variables = ["#{singular_name}: @#{singular_name},\n\t" + "swatch: @swatch"]
          scope = nil
          case nesting
          when :tagable
            form_variables << "tag: @tag"
            form_variables << "parent: @parent"
            # @discipline, not @tag - on the "fresh tag + fresh resource"
            # path (the common case), @tag is a brand new, unpersisted Tag
            # with no prefix/serial yet, so @tag.long_label would be blank
            # or misleading in the new page's header. Confirmed against
            # every real tagable new.html.erb (e.g.
            # electrical/heaters/new.html.erb), which all use
            # @discipline.long_label here instead.
            scope = "scope_text: @discipline.long_label"
          when :none
            scope = "scope_text: @#{singular_name}.long_label"
          else
            form_variables << "#{nesting}: @#{nesting}"
            scope = "scope_text: @#{nesting}.long_label"
          end
          @selectable_association_fields.each do |field|
            form_variables << "#{field[:name].pluralize}: @#{field[:name].pluralize}"
          end
          [form_variables, scope]
        end

        def form_model
          case @nesting
          when :none, :tagable
            "#{singular_name}"
          else
            "[#{@nesting}, #{singular_name}]"
          end
        end

        def form_url
          case @nesting
          when :tagable
            "polymorphic_path([parent, :tagable])"
          else
            nil
          end
        end

        def form_discard
          case @nesting
          when :tagable
            ["tag_tagable_path(tag)", "discipline_tagables_path(tag.discipline, tagable_type: '#{class_name}')"]
          when :none
            ["#{singular_name}", "#{plural_route_name}_path"]
          else
            ["#{singular_name}", "#{@nesting}_#{plural_route_name}_path(#{@nesting})"]
          end
        end

        def index_back_link
          case @nesting
          when :tagable
            action = ":show_discipline"
            record = "@discipline"
          when :none
            action = nil
            record = nil
          else
            action = ":show_#{@nesting}"
            record = "@#{@nesting}"
          end
          [action, record]
        end

        # Electrical::Heater -> "electrical.heaters"; Document -> "documents"
        # Matches SystemTestHelpers#view_key (test/helpers/system_test_helpers.rb),
        # computed here from generator state since the model class doesn't
        # exist yet at generation time.
        def view_key
          @namespaced ? "#{@class_path.join('.')}.#{plural_name}" : plural_name
        end

        def index_scope_text
          case @nesting
          when :tagable
            "[t('activerecord.models.discipline.one'), @discipline.label].join(': ')"
          when :none
            "t('index.all', models: t('activerecord.models.#{i18n_model_scope}.other'))"
          else
            "[t('activerecord.models.#{@nesting}.one'), @#{@nesting}.label].join(': ')"
          end
        end

        def show_back_link
          case @nesting
          when :tagable
            "discipline_tagables_path(@discipline, tagable_type: '#{class_name}')"
          when :none
            "#{index_helper(type: 'path')}"
          else
            "#{@nesting}_#{index_helper(type: 'path')}(@#{@nesting})"
          end
        end

        def edit_button_action(nesting)
          case nesting
          when :tagable
            :edit_tagable
          else
            :edit
          end
        end

        # Used only on the show page's own destroy button - confirmed against
        # every real tagable show.html.erb (e.g. electrical/heaters/show.html.erb,
        # electrical/switchboards/show.html.erb), which all use plain :delete
        # here (unlike the index row's :delete_tagable - a different button).
        def delete_button_action(nesting)
          :delete
        end

        def controller_test_create_params
          params = []
          @attribute_fields.each do |field|
            valid = field.dig(:options, :valid) || 
                    (if [:enum, :enum_translated].include?(field[:type])
                      field.dig(:options, :keys)&.first
                    end)
            params << "#{field[:name].to_sym}: #{controller_test_param_literal(field, valid)}"
          end
          @selectable_association_fields.each do |field|
            params << "#{field[:name]}_id: #{field.dig(:options, :valid).inspect}"
          end
          params
        end

        # A jsonb value is posted as JSON text, as the form's JSON editor
        # submits it (see JsonbTextInput).
        def controller_test_param_literal(field, valid)
          return valid.to_json.inspect if field[:type] == :jsonb && !valid.nil?
          valid.inspect
        end

        # Given content and a byte offset right after an indented block's own
        # key line, returns the offset where that block ends - the first
        # line at the same or shallower indentation, or the end of the
        # content if there is none. Shared between insert_enum_constants
        # (finds where to insert sibling content after an existing block)
        # and RemoveFieldGenerator (finds how much of an existing block to
        # delete) - same "how far does this indented block extend" question
        # either direction.
        def block_end_offset(content, after_index:, indent:)
          rest = content[after_index..]
          block_end = rest =~ /^#{Regexp.escape(indent)}\S/
          after_index + (block_end || rest.length)
        end

        # Shared between ScaffoldGenerator and TagableGenerator - inserts an
        # enum-constants key for the new model into its module's constants
        # file (or core.yml for a non-namespaced model). No nesting-specific
        # logic at all; genuinely identical for every nesting type.
        # A :shared enum field never gets its own entry in the model's own
        # constants key - either it reuses Constants.shared_enums.<name>
        # (nothing to write at all) or it defines that shared entry for the
        # first time (written to shared_enums.yml instead - see
        # insert_shared_enum_constants).
        def own_enum_fields
          @enum_fields.reject { |field| shared_enum_name(field) }
        end

        # Memoized - shared_enum_defined? reads shared_enums.yml's file content
        # live, but insert_enum_constants and insert_translations are
        # separate steps that each write to disk immediately, so a live
        # re-check on the second call would see this very run's own
        # earlier write and wrongly conclude the field already existed.
        # Computed once, from the state before this run touched anything.
        def new_shared_enum_fields
          @new_shared_enum_fields ||= @enum_fields.select { |field| shared_enum_name(field) && !shared_enum_defined?(shared_enum_name(field)) }
        end

        def insert_enum_constants
          constants_file = @namespaced ? "#{class_path[0]}.yml" : "core.yml"
          constants_file = Pathname.new(File.join(destination_root, "config", "constants", constants_file))
          if File.exist?(constants_file)
            content = File.read(constants_file)
            tab = "  "
            if own_enum_fields.any?
              insertion_text = "#{singular_name}:\n"
              own_enum_fields.each do |field|
                field_name = field[:name]
                field_indent = tab * (1 + class_path.count)
                insertion_text += "#{field_indent}#{field_name}:\n"
                if field[:options][:keys].any?
                  field[:options][:keys].each_with_index do |key, index|
                    insertion_text += "#{field_indent}#{tab}#{key}: #{index}\n"
                  end
                end
              end
            else
              insertion_text = "#{singular_name}: {}\n"
            end

            if @namespaced
              module_key = "#{class_path.last}:"
              key_pattern = /^([ \t]*)#{Regexp.escape(module_key)}[ \t]*\n/
              if (match = content.match(key_pattern))
                indent = match[1]
                insert_at = block_end_offset(content, after_index: match.end(0), indent: indent)
                needs_newline = insert_at > 0 && content[insert_at - 1] != "\n"
                content = content[0...insert_at] + (needs_newline ? "\n" : "") + "#{indent}#{tab}#{insertion_text}" + content[insert_at..]
              else
                say_status :error, "#{constants_file.relative_path_from(Rails.root)}: Could not find module key #{module_key}", :red
                return
              end
            else
              content += "\n#{insertion_text}"
            end

            File.write(constants_file, content) unless options[:pretend]
            say_status :update, "#{constants_file.relative_path_from(Rails.root)}: Added #{singular_name} key", :green
          else
            say_status :error, "#{constants_file.relative_path_from(Rails.root)}: Not found", :red
          end

          insert_shared_enum_constants
        end

        # Defines, in shared_enums.yml's top-level shared_enums: key, each
        # :shared enum field that names a Constants.shared_enums entry
        # which doesn't exist yet - i.e. this field is the first one to use
        # that shared name. Fields whose shared name already exists need
        # nothing written here at all (they just reference it - see
        # own_enum_fields).
        def insert_shared_enum_constants
          return if new_shared_enum_fields.empty?

          shared_file = shared_enums_constants_path
          unless File.exist?(shared_file)
            say_status :error, "#{shared_file.relative_path_from(Rails.root)}: Not found", :red
            return
          end
          content = File.read(shared_file)
          tab = "  "
          key_pattern = /^shared_enums:[ \t]*\n/
          unless (match = content.match(key_pattern))
            say_status :error, "#{shared_file.relative_path_from(Rails.root)}: Could not find top-level shared_enums: key - " \
              "add it by hand first", :red
            return
          end

          new_shared_enum_fields.each do |field|
            name = shared_enum_name(field)
            insertion_text = "#{tab}#{name}:\n"
            field[:options][:keys].each_with_index do |key, index|
              insertion_text += "#{tab*2}#{key}: #{index}\n"
            end
            # shared_enums: is always a top-level key (no indent of its own), so
            # its block ends at the next line with zero leading whitespace.
            insert_at = block_end_offset(content, after_index: match.end(0), indent: "")
            needs_newline = insert_at > 0 && content[insert_at - 1] != "\n"
            content = content[0...insert_at] + (needs_newline ? "\n" : "") + insertion_text + content[insert_at..]
          end
          File.write(shared_file, content) unless options[:pretend]
          say_status :update, "#{shared_file.relative_path_from(Rails.root)}: Added #{new_shared_enum_fields.map { |f| shared_enum_name(f) }.join(', ')} to shared_enums:", :green
        end

        # Translations for a brand-new shared enum (see
        # insert_shared_enum_constants) go into the given locale's core
        # models.yml under activerecord.attributes.enums, not the model's
        # own section - a plain (untranslated) :enum field needs nothing
        # written here at all.
        def insert_new_shared_enum_translations(locale)
          translated_new_fields = new_shared_enum_fields.select { |f| f[:type] == :enum_translated }
          return if translated_new_fields.empty?

          core_models_file = Pathname.new(File.join(destination_root, "config", "locales", "core", locale.to_s, "#{locale}.models.yml"))
          unless File.exist?(core_models_file)
            say_status :error, "#{core_models_file.relative_path_from(Rails.root)}: Not found", :red
            return
          end
          content = File.read(core_models_file)
          tab = "  "
          attrs = content.match(/^[ \t]*attributes:[ \t]*\n/)
          unless attrs
            say_status :error, "#{core_models_file.relative_path_from(Rails.root)}: Attributes key not found", :red
            return
          end
          enums_match = content.match(/^([ \t]*)enums:[ \t]*\n/, attrs.end(0))
          unless enums_match
            say_status :error, "#{core_models_file.relative_path_from(Rails.root)}: Could not find " \
              "activerecord.attributes.enums: key - add it by hand first", :red
            return
          end

          translated_new_fields.each do |field|
            name = shared_enum_name(field)
            indent = enums_match[1]
            # Singular - see ApplicationRecord#enum_translation_key.
            insertion_text = "#{indent}#{tab}#{name}:\n"
            field[:options][:keys].each do |key|
              insertion_text += "#{indent}#{tab*2}#{key}: \"#{key.to_s.humanize}\"\n"
            end
            insert_at = block_end_offset(content, after_index: enums_match.end(0), indent: indent)
            needs_newline = insert_at > 0 && content[insert_at - 1] != "\n"
            content = content[0...insert_at] + (needs_newline ? "\n" : "") + insertion_text + content[insert_at..]
          end
          File.write(core_models_file, content) unless options[:pretend]
          say_status :update, "#{core_models_file.relative_path_from(Rails.root)}: Added " \
            "#{translated_new_fields.map { |f| shared_enum_name(f) }.join(', ')} to attributes.enums:", :green
        end

        # Labels for a brand-new shared_label field (see shared_label?) go
        # into the given locale's core models.yml under its top-level
        # attributes: key (a sibling of activerecord:, not nested under
        # it - the namespace ActiveModel::Translation#human_attribute_name
        # already falls back to when no model-specific key exists) - a
        # field reusing an already-shared label needs nothing written
        # here at all (see new_shared_label_fields).
        def insert_shared_label_translations(locale)
          return if new_shared_label_fields.empty?

          core_models_file = Pathname.new(File.join(destination_root, "config", "locales", "core", locale.to_s, "#{locale}.models.yml"))
          unless File.exist?(core_models_file)
            say_status :error, "#{core_models_file.relative_path_from(Rails.root)}: Not found", :red
            return
          end
          content = File.read(core_models_file)
          tab = "  "
          # Captured indent, same reasoning as shared_label_defined? - the
          # top-level attributes: key sits one level under the locale root.
          match = content.match(/^([ \t]*)attributes:[ \t]*\n/)
          unless match
            say_status :error, "#{core_models_file.relative_path_from(Rails.root)}: Could not find top-level " \
              "attributes: key - add it by hand first (see app/models/concerns/ingress_protected.rb)", :red
            return
          end
          indent = match[1]

          new_shared_label_fields.each do |field|
            label = field[:type] == :ip ? "Ingress Protection" : field[:name].humanize
            insertion_text = "#{indent}#{tab}#{field[:name]}: \"#{label}\"\n"
            insert_at = block_end_offset(content, after_index: match.end(0), indent: indent)
            needs_newline = insert_at > 0 && content[insert_at - 1] != "\n"
            content = content[0...insert_at] + (needs_newline ? "\n" : "") + insertion_text + content[insert_at..]
          end
          File.write(core_models_file, content) unless options[:pretend]
          say_status :update, "#{core_models_file.relative_path_from(Rails.root)}: Added " \
            "#{new_shared_label_fields.map { |f| f[:name] }.join(', ')} to top-level attributes:", :green
        end

        # Shared between ScaffoldGenerator and TagableGenerator - edits the
        # model translations file for each locale. No nesting-specific logic
        # anywhere in this method.
        def insert_translations
          Locale.full_locales.each do |locale|
            if @namespaced
              translation_file = Pathname.new(File.join(destination_root, "config", "locales",
              folder, locale.to_s, "#{locale}.#{class_path[-1]}.models.yml"))
            else
              translation_file = Pathname.new(File.join(destination_root, "config", "locales",
              "core", locale.to_s, "#{locale}.models.yml"))
            end
            tab = "  "
            if File.exist?(translation_file)
              content = File.read(translation_file)
              # i18n_model_scope is always a single flat key (e.g.
              # "electrical/heater") regardless of how deeply the Ruby
              # model is namespaced, so the YAML nesting here is always
              # exactly one level under models:/attributes: - class_path's
              # depth doesn't enter into it.
              model_section = tab*3 + "#{i18n_model_scope}:\n" +
                tab*4 + "one: \"#{human_name}\"\n" +
                tab*4 + "other: \"#{human_name.pluralize}\"\n"
              attributes_section = tab*3 + "#{i18n_model_scope}:\n"

              # own_label_fields already excludes every shared-label field
              # (see shared_label?) - an :enum/:enum_translated field's own
              # label is shared right along with its value set once
              # shared: true is set (see shared_enum_name), going to
              # insert_shared_label_translations below instead of here.
              # For an unshared enum_translated field, the pluralized
              # enum-values sub-block below is still written per-model as
              # normal.
              own_label_fields.each do |field|
                attributes_section += tab*4 + "#{field[:name]}: \"#{field[:name].humanize}\"\n"
                if field[:type] == :enum_translated && !shared_enum_name(field)
                  attributes_section += tab*4 + "#{field[:name].pluralize}:\n"
                  field[:options][:keys].each do |key|
                    attributes_section += tab*5 + "#{key}: \"#{key.to_s.humanize}\"\n"
                  end
                end
              end

              model_insertion_regex = /models:[ \t]*(\{\})?\n/
              attributes_insertion_regex = /attributes:[ \t]*(\{\})?\n/
              model_match = content.match(model_insertion_regex)
              unless model_match
                say_status :error, "#{translation_file.relative_path_from(Rails.root)}: Models key not found", :red
                return
              end

              # attributes: appears twice whenever this locale file also
              # carries the top-level shared-label block (see
              # shared_label?), which always comes before activerecord: -
              # searched only after where models: was found, since the
              # per-model attributes: key is its sibling, always
              # following it under activerecord:. Mutated before models:
              # below, since its match position is later in the string
              # and so isn't disturbed by that earlier substitution.
              attributes_match = content.match(attributes_insertion_regex, model_match.end(0))
              if attributes_match
                content[attributes_match.begin(0)...attributes_match.end(0)] = "attributes:\n#{attributes_section}"
                content.sub!(model_insertion_regex) { "models:\n#{model_section}" }
                File.write(translation_file, content) unless options[:pretend]
                say_status :update, "#{translation_file.relative_path_from(Rails.root)}: Added #{class_name} translations", :green
              else
                say_status :error, "#{translation_file.relative_path_from(Rails.root)}: Attributes key not found", :red
              end
            else
              say_status :error, "#{translation_file.relative_path_from(Rails.root)}: Not found", :red
            end

            insert_new_shared_enum_translations(locale)
            insert_shared_label_translations(locale)

            if @namespaced
              views_file = Pathname.new(File.join(destination_root, "config", "locales",
              folder, locale.to_s, "#{locale}.#{class_path[-1]}.views.yml"))
            else
              views_file = Pathname.new(File.join(destination_root, "config", "locales",
              "core", locale.to_s, "#{locale}.views.yml"))
            end
            if File.exist?(views_file)
              content = File.read(views_file)
              tab = "  "
              # The model key sits under the module key for a namespaced
              # model, directly under the locale root for a core model.
              model_indent = @namespaced ? tab*2 : tab
              action_indent = model_indent + tab
              key_indent = action_indent + tab
              views_section = "#{model_indent}#{plural_name}:\n" +
                "#{action_indent}index:\n" +
                "#{key_indent}title:            \"#{human_name.pluralize}\"\n" +
                "#{key_indent}header:           \"#{human_name.pluralize} Schedule for %{scope_text}\"\n" +
                "#{action_indent}edit:\n" +
                "#{key_indent}title:            \"Edit #{human_name}\"\n" +
                "#{key_indent}header:           \"Edit #{human_name}: %{label}\"\n" +
                "#{action_indent}new:\n" +
                "#{key_indent}title:            \"New #{human_name}\"\n" +
                "#{key_indent}header:           \"New #{human_name} in %{scope_text}\"\n" +
                "#{action_indent}show:\n" +
                "#{key_indent}title:            \"#{human_name}\"\n" +
                "#{key_indent}header:           \"#{human_name}: %{label}\"\n"

              if @from_file_import
                import_values = import_locale_values_for(human_name_plural: human_name.pluralize)
                # Scaffold's own nesting is a single fixed symbol (unlike
                # ImportGenerator's dual project+discipline retrofit), so
                # only one header string is ever needed here.
                import_header = @nesting == :project ? import_values[:header_project] : import_values[:header_discipline]
                views_section += "#{action_indent}import:\n" +
                  "#{key_indent}title:            \"#{import_values[:title]}\"\n" +
                  "#{key_indent}header:           \"#{import_header}\"\n"
              end

              if @namespaced
                module_key = class_path.last
                module_key_pattern = /^([ \t]*)#{Regexp.escape(module_key)}:[ \t]*(\{\})?[ \t]*\n?/
                if content.match?(module_key_pattern)
                  content.sub!(module_key_pattern) { "#{$1}#{module_key}:\n#{views_section}" }
                else
                  say_status :error, "#{views_file.relative_path_from(Rails.root)}: #{module_key} key not found", :red
                  return
                end
              else
                content += "\n#{views_section}"
              end

              File.write(views_file, content) unless options[:pretend]
              say_status :update, "#{views_file.relative_path_from(Rails.root)}: Added #{class_name} views translations", :green
            else
              say_status :error, "#{views_file.relative_path_from(Rails.root)}: Not found", :red
            end
          end
        end

        # Shared with TagableGenerator's system_test.rb.erb - a best-effort
        # default for TagableSystemTests' @edit_attributes (only string/text
        # fields work there at present, per its own callers' use of
        # `fill_in`), preferring a field named "notes" since that's the
        # convention nearly every tagable model already follows.
        def tagable_edit_attributes_stub
          field = @attribute_fields.find { |f| f[:name] == "notes" && f[:type].in?(%i[string text]) } ||
                  @attribute_fields.find { |f| f[:type].in?(%i[string text]) }
          return "{}" unless field
          "{ #{field[:name]}: \"Updated value\" }"
        end

        # Shared with TagableGenerator's views/index.html.erb - the fixed
        # part of the "broken/incomplete links" row's colspan (stage + tag +
        # the model's own index fields + the links column). The project
        # column is conditional on current_project at runtime, so it's added
        # separately in the view itself, not here.
        def tagable_index_colspan
          2 + @index_fields.count + 1
        end

        def test_assertions_model(content, nesting)
          # Check for mixins
          if nesting == :tagable
            assert_includes content, "include Tagable"
            assert_includes content, "include Exportable"
          end
          if @ip_fields.any?
            assert_includes content, "include IngressProtected"
          end

          # Check for constants
          @enum_fields.each do |f|
            assert_includes content, "enum :#{f[:name]}, Constants.#{enum_constant_path(f, @i18n_scope)}.to_h"
          end

          # Check for gem macros - the Tagable concern supplies paper_trail
          # for tagables; scaffold models only get it with --versions.
          unless nesting == :tagable
            refute_includes content, "has_paper_trail"
            refute_includes content, "PaperTrailHistory"
          end

          # Check for associations
          @association_fields.each do |field|
            options = belongs_to_options(polymorphic: polymorphic?(field), required: field[:options][:required] == true)
            assert_includes content, "belongs_to :#{field[:name]}#{options}\n"
          end
          unless nesting.in?(%i[none tagable])
            assert_includes content, "belongs_to :#{nesting}"
            assert_includes content, "NESTED_SCOPES = %i[#{nesting}].freeze"
          end
          if nesting == :discipline
            assert_includes content, "has_one :project, through: :discipline"
          elsif nesting.in?(%i[tag document issue])
            assert_includes content, "has_one :discipline, through: :#{nesting}"
            assert_includes content, "has_one :project, through: :discipline"
          end

          # Check for presence validations on required fields
          @required_fields.each do |f|
            assert_includes content, "validates :#{f[:name]}, presence: true"
          end

          # label/long_label are only generated from a :label field -
          # tagables get theirs from the tag.
          if @label_field
            assert_includes content, "def label\n      #{@label_field[:name]}\n    end"
            expected_long_label = nesting == :none ? "label" : "project.chain_label(#{nesting}.long_label, label)"
            assert_includes content, "def long_label\n      #{expected_long_label}\n    end"
          else
            refute_includes content, "def label"
            refute_includes content, "def long_label"
          end
        
          # Check ransackable_attributes
          assert_includes content, "def self.ransackable_attributes"
          match = content.match(/ransackable_attributes.*?\[(.*?)\]/m)
          array_code = match[0][/\[.*\]/m]
          attributes = eval(array_code)

          @searchable_fields.each do |field|
            assert_includes attributes, field[:name].to_s,
              "Expected #{field[:name]} to be in ransackable_attributes"
          end
          %w[created_at updated_at].each do |timestamp|
            assert_includes attributes, timestamp, "Expected #{timestamp} to be in ransackable_attributes"
          end

          # Check ransackable_associations
          assert_includes content, "def self.ransackable_associations"
          match = content.match(/ransackable_associations.*?\[(.*?)\]/m)
          array_code = match[0][/\[.*\]/m]
          attributes = eval(array_code)
          @selectable_association_fields.each do |field|
            assert_includes attributes, field[:name].to_s,
              "Expected #{field[:name]} to be in ransackable_associations"
          end
          @polymorphic_fields.each do |field|
            refute_includes attributes, field[:name].to_s,
              "Expected polymorphic #{field[:name]} not to be in ransackable_associations"
          end
          if nesting == :tagable
            %w[tag tag_discipline tag_discipline_project].each do |field|
              assert_includes attributes, field,
                "Expected #{field} to be in ransackable_associations"
            end
          end

          # Check export_row (Exportable - see app/models/concerns/exportable.rb)
          if nesting == :tagable
            assert_includes content, "def export_row"
            @attribute_fields.each do |field|
              assert_includes content, "\"#{field[:name]}\" => #{field[:name]},"
            end
            assert_includes content, "\"location\" => tag&.location&.label,"
            assert_includes content, "\"stage\" => tag&.stage,"
            assert_includes content, "%w[location stage]"
            @association_fields.each do |field|
              if polymorphic?(field)
                assert_includes content, "\"#{field[:name]}_type\" => #{field[:name]}_type,"
                assert_includes content, "\"#{field[:name]}\" => #{field[:name]}&.long_label,"
              else
                assert_includes content, "\"#{field[:name]}\" => #{field[:name]}&.label,"
              end
            end
            unless @polymorphic_fields.empty?
              assert_includes content, "%w[#{@polymorphic_fields.map { |field| field[:name] }.join(' ')}]"
            end
          end
        end

        def test_assertions_factory(content, nesting)
          assert_includes content, "factory :#{@singular_table_name}"
          assert_includes content, "class: #{@class_name}"
          @selectable_association_fields.each do |field|
            assert_includes content, "association :#{field[:name]}"
          end
          @polymorphic_fields.each do |field|
            refute_includes content, "association :#{field[:name]}"
          end
          @attribute_fields.each do |field|
            valid = field.dig(:options, :valid) ||
              (if [:enum, :enum_translated].include?(field[:type])
                field.dig(:options, :keys)&.first
              end)
            if field_unique?(field)
              assert_includes content, "sequence(:#{field[:name]}) { |n| \"#{valid}\#{n}\" }"
            else
              assert_match(/#{field[:name]}\s+\{\s+#{valid.inspect}\s*\}/, content)
            end
          end
        end

        def test_assertions_model_test(content, nesting = nil)
          assert_includes content, "class #{@model_class_name}Test < ActiveSupport::TestCase"
          required_attributes = @required_fields - @association_fields
          required_associations = @required_fields & @association_fields
          if required_attributes.any?
            assert_includes content, "test_required_fields(#{required_attributes.map { |f| ":#{f[:name]}" }.join(", ")})"
          end
          if required_associations.any?
            assert_includes content, "test_required_associations(#{required_associations.map { |f| ":#{f[:name]}" }.join(", ")})"
          end
          if @unique_fields.any?
            assert_includes content, "test_unique_fields(#{unique_test_macro_args(@unique_fields).join(", ")})"
          end
          assert_includes content, "include ModelTestMacros" unless nesting == :tagable
          @enum_fields.each do |field|
            assert_includes content, enum_field_test_call(field)
          end
          translated_fields = @enum_fields.select { |f| f[:type] == :enum_translated }
          if translated_fields.any?
            assert_includes content, "test_enum_translations(#{translated_fields.map { |f| ":#{f[:name]}" }.join(", ")})"
          end
          if @ip_fields.any?
            assert_includes content, "test_ingress_protection_format"
            assert_includes content, "test_ip_rating_display"
          end

          # Exportable (see app/models/concerns/exportable.rb)
          if nesting == :tagable
            assert_includes content, "export_scope returns only #{singular_name.pluralize} belonging to the given discipline"
            assert_includes content, "export_row returns a stable id and the #{singular_name}'s exportable fields"
          end
        end

        def test_assertions_migration(content, nesting)
          # Check fields are created, with null: false for required fields.
          assert_includes content, "class Create#{@class_name.gsub('::', '')}"
          assert_includes content, "create_table :#{@table_name}"
          @attribute_fields.each do |field|
            field_type =
              case field[:type]
              # Check for translation of custom types
              when :enum, :enum_translated
                "integer"
              when :ip
                "string"
              else
                field[:type].to_s
              end
            target = "t.#{field_type} :#{field[:name]}"
            options = []
            if field.dig(:options, :required)
              options << "null: false"
            end
            if field.dig(:options, :index) && !field_unique?(field)
              options << "index: true"
            end
            target = /
              t\.#{field_type}\s+:#{field[:name]}   # start of the column
              (.*?)                   # capture everything after
              (?=\n\s*t\.|\nend)      # stop at next column or end
            /mx
            match = content.match(target)
            assert match, "Expected to find t.#{field_type} :#{field[:name]}"
            options.each do |opt|
              assert_includes match[1], opt,
                "Expected #{opt} in definition of #{field[:name]}"
            end
          end
          @association_fields.each do |field|
            assert_includes content, "t.references :#{field[:name]}, #{reference_options(polymorphic?(field), unique: unique_reference_index?(field))}\n"
          end
          unless nesting.in?(%i[none tagable])
            assert_includes content, "t.references :#{nesting}, foreign_key: true"
          end
          @unique_fields.each do |field|
            association = @association_fields.include?(field)
            columns = unique_index_columns(field[:name], unique_scope_fields(field), association:).map { |c| ":#{c}" }.join(', ')
            if association && unique_reference_index?(field)
              refute_includes content, "add_index :#{@table_name}, [#{columns}], unique: true"
            else
              assert_includes content, "add_index :#{@table_name}, [#{columns}], unique: true"
            end
            refute_includes content, "add_index :#{@table_name}, [:#{field[:name]}]" if association
          end
        end

        # Hardcoded rather than derived from policy_resource_class, so this
        # actually catches a regression in that method instead of trivially
        # agreeing with it.
        def expected_policy_superclass(nesting)
          case nesting
          when :project then "ProjectResourcePolicy"
          when :discipline, :tag, :document, :issue then "DisciplineResourcePolicy"
          when :none then "ApplicationPolicy"
          end
        end

        def test_assertions_policy(content, nesting)
          assert_includes content, "class #{@model_class_name}Policy < #{expected_policy_superclass(nesting)}"
          if nesting.in?(%i[tag document issue])
            assert_includes content, "scope.joins(#{nesting}: :discipline)"
          else
            refute_includes content, "class Scope < ApplicationPolicy::Scope"
          end
        end

        def test_assertions_policy_test(content, nesting)
          assert_includes content, "class #{@model_class_name}PolicyTest < ActiveSupport::TestCase"
          unless nesting == :none
            assert_includes content, "include #{expected_policy_superclass(nesting)}Test"
          end
        end

        def test_assertions_controller(content, nesting)
          assert_includes content, "class #{@model_class_name.pluralize}Controller < ApplicationController"
          target = /
            def\s+resource_params\s*
            params\.require\(:#{@singular_table_name}\)\s*
            \.permit\(
            (.*?)\)
          /mx
          match = content.match(target)
          assert match, "Expected to find def params..."
          @attribute_fields.each do |field|
            assert_includes match[1], field[:name]
          end
          assert_permits_association_columns(match[1])
          @selectable_association_fields.each do |field|
            assert_includes content, "@#{field[:name].pluralize} = policy_scope(#{field[:name].classify})"
          end
          @polymorphic_fields.each do |field|
            refute_includes content, "policy_scope(#{field[:name].classify})"
          end
        end

        def test_assertions_controller_extension(content)
          assert_includes content, "module #{@module_name}"
          assert_includes content, "module #{@model_class_name}Extension"
          target = /
            def\s+tagable_params\s*
            params\.require\(:#{@singular_table_name}\)\s*
            \.permit\(
            (.*?)\)
          /mx
          match = content.match(target)
          assert match, "Expected to find def tagable_params..."
          @attribute_fields.each do |field|
            assert_includes match[1], field[:name]
          end
          assert_permits_association_columns(match[1])
          @selectable_association_fields.each do |field|
            assert_includes content, "@#{field[:name].pluralize} = policy_scope(#{field[:name].classify})"
          end
          @polymorphic_fields.each do |field|
            refute_includes content, "policy_scope(#{field[:name].classify})"
          end
        end

        # permit_args is the argument list of a generated permit(...) call.
        def assert_permits_association_columns(permit_args)
          @selectable_association_fields.each do |field|
            assert_includes permit_args, ":#{field[:name]}_id"
          end
          @polymorphic_fields.each do |field|
            association_columns(field[:name], true).each do |column|
              refute_includes permit_args, ":#{column}"
            end
          end
        end

        def test_assertions_index_view(content, nesting)
          # The policy check target differs from the nav_button record for
          # :tagable - see index.html.erb's own new_policy_target logic:
          # tagable models share one generic tags association for policy
          # purposes, but the nav_button's record just needs a new
          # instance of the actual class for labeling/path purposes.
          policy_target = nesting == :tagable ? "@discipline.tags.build()" : new_build(nesting)
          if nesting == :tagable
            # As every real tagable index.html.erb (e.g.
            # electrical/heaters/index.html.erb): the buttons are guarded on
            # @discipline.present?, then each on its own policy check.
            assert_includes content, "<% if @discipline.present? %>"
            assert_includes content, "if policy(#{policy_target}).new?"
          else
            assert_includes content, "if policy(#{policy_target}).new?"
          end
          assert_includes content, "nav_button(action: :new, path: #{new_path(nesting)}, record: #{new_build(nesting)}"
          if nesting == :tagable
            # Every tagable is imported and exported through TagablesController.
            assert_includes content, "tagable_policy = policy(@discipline.tags.build(tagable_type: '#{@class_name}'))"
            assert_includes content, "import_discipline_tagables_path(@discipline, tagable_type: '#{@class_name}') if tagable_policy.import?"
            assert_includes content, "copy_discipline_tagables_path(@discipline, tagable_type: '#{@class_name}') if tagable_policy.copy?"
            assert_includes content, "if tagable_policy.export?"
            assert_includes content, "export_discipline_tagables_path(@discipline, tagable_type: '#{@class_name}', " \
              "q: params[:q]&.to_unsafe_h, group_by: group_by, format: :xlsx)"
          end
          assert_includes content, "<%# Index action buttons - generator insertion point %>"
          assert_includes content, "<%= search_button(f) %>"
          @searchable_fields.each do |field|
            if field[:type].in?(%i[enum enum_translated])
              assert_includes content, "<%= enum_search_select(f, #{@class_name}, :#{field[:name]}) %>"
              refute_includes content, "f.search_field :#{field[:name]}_cont"
              next
            end
            assert_includes content, "f.search_field :#{field[:name]}_cont"
            # human_attribute_name, not a raw t() call with a literal
            # per-model key - a shared_label field (e.g. :ip) never gets a
            # per-model key at all, and human_attribute_name is the one
            # lookup that correctly falls back to its shared top-level key
            # (see ScaffoldHelper#shared_label?) while still resolving a
            # normal field's own per-model key the same as before.
            assert_includes content, "placeholder: #{@class_name}.human_attribute_name(:#{field[:name]})"
          end
          header = File.join(*@class_path, @plural_name, "header")
          assert_includes content, "render '#{header}'"
          row = File.join(*@class_path, @plural_name, "row")
          assert_includes content, "render '#{row}', row: row"
        end

        def test_assertions_header_view(content, nesting)
          @index_fields.each do |field|
            if polymorphic?(field)
              assert_includes content, polymorphic_header_cell(field[:name])
              refute_includes content, "sort_link(@q, :#{field[:name]})"
            else
              assert_includes content, "<th scope=\"col\"><%= sort_link(@q, :#{field[:name]})"
            end
          end
          refute_match(/<th\b(?![^>]*scope=)/, content, "every <th> needs a scope")
        end

        def test_assertions_row_view(content, nesting)
          @index_fields.each do |field|
            case field[:type]
            when :string
              assert_includes content, "index_attribute(row, :#{field[:name]}"
            when :enum, :enum_translated, :integer, :bigint, :decimal, :float, :boolean, :date, :datetime, :timestamp, :jsonb, :binary, :ip
              assert_includes content, "index_attribute(row, :#{field[:name]}, type: :#{field[:type]}"
            end
          end
          if nesting == :tagable
            assert_includes content, "nav_button(action: :show_tagable, record: row, icon_only: true)"
            assert_includes content, "nav_button(action: :edit_tagable, record: row, icon_only: true)"
            assert_includes content, "nav_button(action: :delete_tagable, record: row, icon_only: true)"
          else
            assert_includes content, "nav_button(action: :show, record: row, icon_only: true)"
            assert_includes content, "nav_button(action: :edit, record: row, path: edit_#{singular_table_name}_path(row), icon_only: true)"
            assert_includes content, "nav_button(action: :delete, record: row, icon_only: true)"
          end
        end

        def test_assertions_show_view(content, nesting)
          case nesting
          when :tagable
            action_suffix = "_tagable"
            index_action = "index_discipline"
            index_policy_target = "@#{@singular_name}.tag"
            new_record = new_build(nesting)
            edit_path_fragment = "path: edit_tag_tagable_path(@tag), "
            delete_path_fragment = "path: tag_tagable_path(@tag), "
          else
            action_suffix = ""
            index_action = "index"
            index_policy_target = "@#{@singular_name}"
            new_record = "@#{@singular_name}"
            edit_path_fragment = ""
            delete_path_fragment = ""
          end
          assert_includes content, "<% provide(:title, t('.title')) %>"
          assert_includes content, "policy(#{index_policy_target}).index?"
          assert_includes content, "nav_button(action: :#{index_action}, path: #{index_path(nesting)}, record: @#{@singular_name})"
          assert_includes content, "nav_button(action: :previous#{action_suffix}, record: @neighbours[0])"
          assert_includes content, "nav_button(action: :next#{action_suffix}, record: @neighbours[1])"
          assert_includes content, "<%= t('.header', label: "
          assert_includes content, "nav_button(action: :#{edit_button_action(nesting)}, #{edit_path_fragment}record: @#{@singular_name})"
          assert_includes content, "nav_button(action: :#{delete_button_action(nesting)}, #{delete_path_fragment}record: @#{@singular_name})"
          assert_includes content, "nav_button(action: :new, path: #{new_path(nesting)}, record: #{new_record}"
          # Tagables always have version history; scaffold models only with --versions.
          if nesting == :tagable
            test_assertions_show_view_versions(content, policy_target: "@#{@singular_name}.tag")
          else
            refute_includes content, "@historical_version"
            refute_includes content, "shared/versions"
          end
          @attribute_fields.each do |field|
            case field[:type]
            # Breaking these lines causes errors...
            when :string
              assert_includes content, "show_attribute(@#{@singular_name}, :#{field[:name]})"
            when :integer, :bigint, :boolean, :date, :datetime, :timestamp, :time, :enum, :enum_translated, :ip
              assert_includes content, "show_attribute(@#{@singular_name}, :#{field[:name]}, type: :#{field[:type]}"
            when :float, :decimal
              assert_includes content, "show_attribute(@#{@singular_name}, :#{field[:name]}, type: :#{field[:type]}"
            when :text, :jsonb
              assert_includes content, "show_attribute(@#{@singular_name}, :#{field[:name]}, type: :#{field[:type]}"
            when :binary
              assert_includes content, "PLACEHOLDER FOR BINARY FIELD"
            end
          end
          case nesting
          when :tag, :discipline, :project
            assert_includes content, "show_association(@#{@singular_name}, :#{nesting})"
          when :tagable
            assert_includes content, "show_association(@#{@singular_name}, :tag)"
          end
          @association_fields.each do |field|
            assert_includes content, "show_association(@#{@singular_name}, :#{field[:name]})"
          end
        end

        # Version history pieces of a show view: buttons hidden on a
        # historical snapshot, the restore button, the banner and the card.
        def test_assertions_show_view_versions(content, policy_target:)
          assert_includes content, "<% unless @historical_version %>"
          assert_includes content, "<% if @historical_version && policy(#{policy_target}).restore? %>"
          assert_includes content, "nav_button(action: :restore, path: restore_version_path_for(@#{@singular_name}, @historical_version), record: @#{@singular_name})"
          assert_includes content, "render 'shared/historical_banner', version: @historical_version if @historical_version"
          assert_includes content, "render 'shared/versions', record: @#{@singular_name}, versions: @versions"
        end

        def test_assertions_new_view(content, nesting)
          form_variables, scope = set_form_variables(nesting)
          assert_includes content, "provide(:title, t('.title'))"
          assert_includes content, "provide(:header, t('.header'"
          if scope.present?
            assert_includes content, scope
          end
          assert_includes content, "render partial"
          assert_includes content, [*form_variables].join(",\n\t")
          # _form.html.erb references a bare `parent` local for its
          # polymorphic_path - must be passed through as a local here too
          assert_includes content, "parent: @parent" if nesting == :tagable
        end

        def test_assertions_edit_view(content, nesting)
          form_variables, scope = set_form_variables(nesting)
          assert_includes content, "provide(:title, t('.title'))"
          assert_includes content, "provide(:header, t('.header', label: @#{@singular_name}.long_label))"
          assert_includes content, "render partial"
          assert_includes content, [*form_variables].join(",\n\t")
        end

        def test_assertions_form_view(content, nesting)
          assert_includes content, "yield(:header)"
          assert_includes content, "html: { novalidate: true }"
          case nesting
          when :none, :tagable
            assert_includes content, "bootstrap_form_with(model: #{@singular_name}"
          else
            assert_includes content, "bootstrap_form_with(model: [#{nesting}, #{@singular_name}]"
          end
          @fields.each do |field|
            case field[:type]
            when :string
              assert_match(/form_field\(f,\s*:#{field[:name]}/, content)
            when :text
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:text/, content)
            when :jsonb
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:jsonb/, content)
            when :integer, :bigint, :float, :decimal
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:number/, content)
            when :datetime, :timestamp, :time
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:datetime/, content)
            when :date
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:date/, content)
            when :boolean
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:boolean/, content)
            when :enum
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:enum\)/, content)
            when :enum_translated
              assert_match(/form_field\(f,\s*:#{field[:name]},\s*type:\s*:enum_translated/, content)
            when :references, :belongs_to
              if polymorphic?(field)
                refute_match(/:#{field[:name]}_(?:id|type)\b/, content)
              else
                assert_match(/options_from_collection_for_select\(@#{field[:name].to_s.pluralize},\s*:id,\s*:label/, content)
                assert_match(/form_field\(f,\s*:#{field[:name]}_id,\s*type:\s*:select/, content)
              end
            when :ip
              assert_match(%r{render\s*["']shared/ip_rating["']}, content)
            end
          end
        end

        def test_assertions_card_view(content, nesting)
          # Anchored on "<%=", not just the bare call - assert_includes on the
          # bare text can't tell a rendered "<%= ... %>" from a silent,
          # output-dropping "<% ... %>" (confirmed missing here once already).
          assert_includes content, "<%= nav_link(action: :show, record: #{singular_name}) %>"
          @attribute_fields.each do |field|
            case field[:type]
            # Breaking these lines causes errors...
            when :string
              assert_includes content, "show_attribute(#{singular_name}, :#{field[:name]})"
            when :integer, :bigint, :boolean, :date, :datetime, :timestamp, :time, :enum, :enum_translated, :ip
              assert_includes content, "show_attribute(#{singular_name}, :#{field[:name]}, type: :#{field[:type]}"
            when :float, :decimal
              assert_includes content, "show_attribute(#{singular_name}, :#{field[:name]}, type: :#{field[:type]}"
            when :text, :jsonb
              assert_includes content, "show_attribute(#{singular_name}, :#{field[:name]}, type: :#{field[:type]}"
            when :binary
              assert_includes content, "PLACEHOLDER FOR BINARY FIELD"
            end
          end
          @association_fields.each do |field|
            assert_includes content, "show_attribute(#{singular_name}, :#{field[:name]}, type: :association)"
          end
        end

        def test_assertions_controller_test(content, nesting)
          assert_includes content, "class #{@model_class_name.pluralize}ControllerTest"
          case nesting
          when :tag, :document, :discipline
            assert_includes content, "@nesting = #{nesting.inspect}"
            assert_includes content, "setup_controller_test"
            assert_includes content, "include ControllerTestHelper"
            assert_includes content, "@resource = create(:#{@singular_table_name}, #{nesting.to_s}: @#{nesting.to_s})"
          when :project
            # Project-scoped resources have no single universal "required
            # role" convention the way discipline-nested ones do (see
            # ChangeManagement::RequestsControllerTest) - setup_controller_test
            # doesn't apply here, so the generator writes the manual setup
            # instead, with a TODO for whatever role(s) this resource needs.
            # test_setup_is_valid (ControllerTestHelper) adapts itself to the
            # absence of @discipline, so no override is needed here.
            assert_includes content, "@nesting = :project"
            assert_includes content, "include ControllerTestHelper"
            assert_includes content, "setup_projects_and_users"
            assert_includes content, "@accredited_user = create(:user)"
            assert_includes content, "@accredited_user_other_project = create(:user)"
            assert_includes content, "@resource = create(:#{@singular_table_name}, project: @project)"
          when :tagable
            # Confirmed against every real tagable controller test (e.g.
            # test/controllers/electrical/switchboards_controller_test.rb) -
            # no @nesting assignment, and a different setup method entirely
            # (TagableControllerTests never defines setup_controller_test).
            assert_includes content, "include TagableControllerTests"
            assert_includes content, "tests TagablesController"
            assert_includes content, "def tagable_type"
            assert_includes content, "setup_tagables_controller_test"
          when :none
            assert_includes content, "@nesting = #{nesting.inspect}"
            assert_includes content, "setup_controller_test"
            assert_includes content, "@resource = create(:#{@singular_table_name})"
          end
          assert_includes content, "def create_params"
          if nesting == :tagable
            refute_match(/def create_params\s*\{\s*\w+:\s*\{/, content)
          else
            assert_match(/def create_params\s*\{ #{@singular_table_name}: \{/, content)
          end
          (@fields - @polymorphic_fields).each do |field|
            assert_includes content, "#{field[:name]}"
          end
          @selectable_association_fields.each do |field|
            assert_match(/\b#{field[:name]}_id: /, content)
          end
          @polymorphic_fields.each do |field|
            refute_match(/\b#{field[:name]}_(?:id|type): /, content)
          end
        end

        def test_assertions_system_test(content, nesting)
          assert_includes content, "class #{@model_class_name.pluralize}SystemTest < ApplicationSystemTestCase"
          assert_includes content, "include Devise::Test::IntegrationHelpers"
          assert_includes content, "include Warden::Test::Helpers"
          assert_includes content, "include NestedResourceSystemTests"
          assert_includes content, index_path(nesting)
          assert_includes content, new_path(nesting)
          parent = nesting == :none ? "nil" : "@#{nesting}"
          assert_includes content, "setup_nested_resources(#{nesting.inspect}, #{parent})"
          @nesting = nesting # index_scope_text reads @nesting, not an argument
          assert_includes content, "I18n.t(\"#{view_key}.index.header\", scope_text: #{index_scope_text})"
          assert_includes content, "I18n.t(\"#{view_key}.index.title\")"

          text = @index_field_names.join(" ")
          assert_includes content, "@index_fields = %i[#{text}]"

          text = @searchable_field_names.join(" ")
          assert_includes content, "@search_fields = %i[#{text}]"

          text = @attribute_names.join(" ")
          assert_includes content, "@show_fields = %i[#{text}]"

          text = @association_names.join(" ")
          assert_includes content, "@show_associations = %i[#{text}]"

          text = @form_field_names.map { |f| "#{f}: nil" }.join(", ")
          assert_includes content, "@new_fields = { #{text} }"
        end
    end
  end
end