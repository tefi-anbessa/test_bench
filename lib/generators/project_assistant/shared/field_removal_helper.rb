# frozen_string_literal: true
module ProjectAssistant
  module Shared
    # Supports RemoveFieldGenerator - the mirror image of ScaffoldHelper's
    # insert_* methods. Those only ever insert new content at a fixed
    # anchor; nothing in this codebase previously needed to read back an
    # existing generated file, locate a specific field's declaration in it,
    # and remove just that - this module is that capability.
    module FieldRemovalHelper
      private

        # === Discovery - reads the live model class, never model.rb/schema.rb
        # text. A model's own files can (and, confirmed in this app, already
        # do - see app/models/electrical/switchboard.rb) drift from exactly
        # what the generator would have written, so this is the one source
        # of truth that's always accurate: the schema and model Ruby code
        # that's actually loaded and running.

        def discover_field
          @model_class = class_name.safe_constantize
          unless @model_class && @model_class < ActiveRecord::Base
            say_status :error, "#{class_name} is not a known ActiveRecord model", :red
            raise Thor::Error, "Aborting generator"
          end

          reflection = @model_class.reflect_on_association(field_name.to_sym)
          @polymorphic = false
          if reflection&.belongs_to?
            @kind = :association
            @polymorphic = reflection.polymorphic? == true
            @required = reflection.options[:optional] != true
            @unique = @model_class.validators_on(field_name.to_sym).any? { |v| v.is_a?(ActiveRecord::Validations::UniquenessValidator) }
            @is_enum = false
          else
            column = @model_class.columns_hash[field_name]
            unless column
              say_status :error, "#{field_name.inspect} is not a column or association on #{class_name}", :red
              raise Thor::Error, "Aborting generator"
            end
            @kind = :attribute
            @column_type = column.type
            # Postgres reports both bigint and integer columns as :integer -
            # sql_type is the only reliable signal, needed for a correct
            # remove_column migration (every other touchpoint's own pattern
            # already treats integer/bigint alike, so this only matters here).
            @sql_type = column.sql_type.match?(/bigint/i) ? :bigint : @column_type
            @is_enum = @model_class.defined_enums.key?(field_name)
            @enum_keys = @is_enum ? @model_class.defined_enums[field_name].keys : []
            @is_ip = (field_name == "ingress_protection" && @column_type == :string)
            # SEARCHABLE_TYPES/INDEX_TYPES are defined in the generator's own
            # type vocabulary (:enum is its own type there), not raw AR
            # column types - an enum column's real column.type is always
            # :integer (confirmed: Instrument::PressureTransmitter#movement_type
            # reports :integer), which is excluded from SEARCHABLE_TYPES. Using
            # @column_type directly for those checks would silently skip
            # every enum field's search-related touchpoints - not reported
            # as missing, just never attempted at all. @classification_type
            # is what every INDEX_TYPES/SEARCHABLE_TYPES check should use
            # instead; @column_type stays the real column type, still needed
            # as-is for the migration.
            @classification_type = @is_enum ? :enum : @column_type
            validators = @model_class.validators_on(field_name.to_sym)
            @required = validators.any? { |v| v.is_a?(ActiveModel::Validations::PresenceValidator) }
            @unique = validators.any? { |v| v.is_a?(ActiveRecord::Validations::UniquenessValidator) }
          end

          # Only @is_tagable is actually load-bearing below (it picks which
          # file the controller touchpoint lives in - *_extension.rb vs
          # *_controller.rb). NESTED_SCOPES/nesting shape isn't consulted
          # by any removal logic - a dual-scope model's hand-evolved
          # controller/views just show up as ordinary missing touchpoints
          # in the normal report, same as any other hand-edit, with no
          # special-cased precondition needed.
          @is_tagable = @model_class.include?(Tagable)

          # Models with their own Import:: service (confirmed: only Tag and
          # Electrical::Motor today, but issue #54's own discussion expects
          # more as import becomes the default for tagables/catalog models)
          # centralize their permit list into this model-level constant,
          # shared with the import service - params.require(...).permit(
          # *Model::IMPORTABLE_ATTRIBUTES) has no per-field token at all, so
          # the generic controller_permit touchpoint has nothing to find
          # there. const_defined?(..., false) - this model's own constant,
          # not one it happens to inherit.
          @has_importable_attributes = @model_class.const_defined?(:IMPORTABLE_ATTRIBUTES, false)

          # A plain index is always single-column (field_name itself). A
          # unique index may be composite (scoped) - its real column set
          # is read back from the live index rather than re-derived from
          # the validator's :scope option, so this stays correct even if
          # the two were ever hand-edited out of sync.
          # An association's index is on its foreign key column. Its own
          # single-column index goes with remove_reference, so only a
          # composite (scoped) unique index needs a remove_index of its own.
          index_column = @kind == :association ? "#{field_name}_id" : field_name
          if @unique
            existing_index = @model_class.connection.indexes(@model_class.table_name)
              .find { |idx| idx.unique && idx.columns.map(&:to_s).include?(index_column) }
            @index_columns = existing_index&.columns&.map(&:to_sym) || [index_column.to_sym]
            @index_exists = existing_index.present? && (@kind == :attribute || @index_columns.size > 1)
          else
            @index_columns = [field_name.to_sym]
            @index_exists = @kind == :attribute &&
              @model_class.connection.index_exists?(@model_class.table_name, field_name)
          end
        end

        # === Shared-field discovery (see ScaffoldHelper#shared_label?/
        # #shared_enum_name) - whether this field's enum value-set/label
        # is the shared one, and whether this removal would be the last
        # reference to it anywhere in the app, in which case the shared
        # entry itself (not just this model's own reference to it) should
        # come out too rather than being left behind as dead data.

        # Whether field_name's enum is the shared Constants.shared_enums.<name>
        # one rather than this model's own - read from the model's own
        # generated source text, the one place that actually distinguishes
        # the two forms (see ScaffoldHelper#enum_constant_path);
        # defined_enums alone can't tell a shared value hash apart from a
        # coincidentally identical bespoke one.
        def shared_enum_field?
          return false unless @is_enum
          File.exist?(model_path) &&
            File.read(model_path).match?(/enum :#{Regexp.escape(field_name)}, Constants\.shared_enums\.#{Regexp.escape(field_name)}\.to_h/)
        end

        # Whether any OTHER model in the app still declares this same
        # shared enum - scanned as text, same reasoning as
        # shared_enum_field?, excluding only the model whose own
        # declaration is being removed by this very run (still present in
        # its file at this point - nothing has been written yet).
        def other_model_shares_enum?
          pattern = /Constants\.shared_enums\.#{Regexp.escape(field_name)}\.to_h/
          this_file = File.expand_path(model_path)
          Dir.glob(File.join(destination_root, "app", "models", "**", "*.rb")).any? do |path|
            next false if File.expand_path(path) == this_file
            File.read(path).match?(pattern)
          end
        end

        # Whether field_name's own label is the shared top-level one (see
        # ScaffoldHelper#shared_label?) rather than a per-model entry. A
        # plain shared field leaves no trace of its own in model.rb (unlike
        # a shared enum's literal Constants.shared_enums.<name> reference), so the
        # one place that distinguishes it is whether this model's own
        # locale entry for it exists at all - absent, while the shared
        # top-level key exists, means this model relies on the shared one.
        # Governed by shared_enum_field? instead when this field is an
        # enum - shared: true dedupes an enum's label right along with its
        # value set (see ScaffoldHelper#shared_label?), so the two must
        # always agree on which model(s) still reference it.
        def shared_label_field?
          return false if shared_enum_field?
          en_file = locale_model_file(:en)
          return false unless File.exist?(en_file)
          content = File.read(en_file)
          !own_label_exists?(content) && shared_label_defined?(field_name)
        end

        def own_label_exists?(content)
          m = locale_attributes_model_match(content)
          return false unless m
          block_end = block_end_offset(content, after_index: m.end(0), indent: m[1])
          content[m.end(0)...block_end].match?(/^([ \t]*)#{Regexp.escape(field_name)}:[ \t]*".*?"\n/)
        end

        # Whether any OTHER live model still has a column with this exact
        # name - the only usable signal for a plain shared label's "still
        # referenced elsewhere" question, since (per shared_label_field?)
        # it leaves no file-based trace distinguishing it from an ordinary
        # column that merely happens to share the name. A coincidentally
        # identical but genuinely unrelated column on another model would
        # be indistinguishable from this and treated the same way -
        # matching this codebase's own convention that a field name shared
        # via shared: true is always shared wherever it recurs (see
        # docs/GENERATORS.md's :shared entry; voltage_rating on Cable and
        # Electrical::Switchboard). Eager-loads first so this isn't a false
        # negative just because some other model hasn't been referenced
        # yet in this process.
        def other_model_has_column?
          Rails.application.eager_load!
          ActiveRecord::Base.descendants.any? do |klass|
            # Name, not object identity - a reloaded/anonymous class from
            # an earlier incarnation of this same model (e.g. a dynamically
            # redefined test class still lingering in descendants,
            # uncollected, with its own stale column cache) must be
            # excluded too, or it reads as a distinct "other" model.
            next false if klass == @model_class || klass.name == @model_class.name || klass.abstract_class?
            next false unless klass.table_exists?
            klass.column_names.include?(field_name)
          rescue StandardError
            false
          end
        end

        # activerecord.attributes.enums: in a core locale models.yml,
        # anchored past activerecord:'s own attributes: block specifically.
        # The same file may also carry a top-level attributes: key for
        # shared labels (see ScaffoldHelper#shared_label?), which always
        # comes first - an unanchored search for "attributes:" alone would
        # find that one instead (see insert_translations' fix for this
        # same ambiguity, in scaffold_helper.rb).
        def locale_enums_match(content)
          activerecord = content.match(/^([ \t]*)activerecord:[ \t]*\n/)
          return nil unless activerecord
          attrs = content.match(/^([ \t]*)attributes:[ \t]*\n/, activerecord.end(0))
          return nil unless attrs
          content.match(/^([ \t]*)enums:[ \t]*\n/, attrs.end(0))
        end

        # A shared resource (enum key translations/top-level attributes:)
        # always lives in the core locale files, never a namespaced model's
        # own - unlike locale_model_file, which branches on @namespaced for
        # a field's own (non-shared) content.
        def core_locale_model_file(locale)
          Pathname.new(File.join(destination_root, "config", "locales", "core", locale.to_s, "#{locale}.models.yml"))
        end

        # === Shared removal primitives

        # Whether a named child block exists directly under a parent key
        # found by parent_finder (a content -> MatchData/nil callable,
        # since some parents - see locale_enums_match - need more than a
        # single anchored regex to find reliably).
        def shared_sub_block_present?(content, child_key_regex, parent_finder:)
          parent_match = parent_finder.call(content)
          return false unless parent_match
          parent_indent = parent_match[1] || ""
          block_end = block_end_offset(content, after_index: parent_match.end(0), indent: parent_indent)
          content[parent_match.end(0)...block_end].match?(child_key_regex)
        end

        # Removes a named child block nested directly under a parent key
        # (found the same way as shared_sub_block_present?), leaving the
        # parent key's own line in place even if now empty - bare "key:\n",
        # never collapsed to "key: {}". shared_enum_defined?/
        # insert_new_shared_enum_translations/locale_enums_match all search
        # for exactly that bare form when a later run needs to add a new
        # shared enum, so collapsing it here would break that - unlike
        # remove_nested_yaml_block's per-model key, whose {} collapse
        # matches ScaffoldGenerator's own insertion shape instead.
        def remove_shared_sub_block(content, child_key_regex, parent_finder:)
          parent_match = parent_finder.call(content)
          return content unless parent_match
          parent_indent = parent_match[1] || ""
          parent_block_start = parent_match.end(0)
          parent_block_end = block_end_offset(content, after_index: parent_block_start, indent: parent_indent)

          child_match = content.match(child_key_regex, parent_block_start)
          return content unless child_match && child_match.begin(0) < parent_block_end

          child_block_end = block_end_offset(content, after_index: child_match.end(0), indent: child_match[1])
          content[0...child_match.begin(0)] + content[child_block_end..]
        end

        # Deletes a single whole line matched by line_regex (which must
        # itself match through to, and including, the line's trailing
        # newline). Returns content unchanged if the pattern isn't present -
        # callers only call this once they already know (from the locate
        # phase) that it matched.
        def remove_whole_line(content, line_regex)
          content.sub(line_regex, "")
        end

        # Removes one token from inside a comma/space-separated inner list
        # and returns just the updated inner text (not the whole content) -
        # the plain-array/plain-list case, used where the enclosing literal
        # is never deleted outright even if it becomes empty (e.g. the
        # ransack arrays, which stay valid Ruby as `[]`). Prefers to also
        # consume a trailing separator (so "a, b, c" minus "b" leaves
        # "a, c" not "a, , c"), falling back to a leading one for the last
        # element in the list.
        def remove_list_element(inner, token_regex, separator: ",")
          sep_pattern = Regexp.escape(separator)
          new_inner = inner.sub(/#{token_regex}\s*#{sep_pattern}\s*/, "")
          new_inner = new_inner.sub(/#{sep_pattern}\s*#{token_regex}/, "") if new_inner == inner
          new_inner.sub(token_regex, "")
        end

        # Removes one comma/space-separated element from inside an enclosing
        # literal (an array, a permit(...) list, a hash). enclosing_regex
        # must capture the literal's inner text as group 1; token_regex
        # matches just the one element to remove within that captured text.
        def remove_bracket_element(content, enclosing_regex, token_regex, separator: ",")
          match = content.match(enclosing_regex)
          return content unless match

          new_inner = remove_list_element(match[1], token_regex, separator: separator)
          content[0...match.begin(1)] + new_inner + content[match.end(1)..]
        end

        # Removes one argument from a method call's arglist, deleting the
        # whole call (and its line) outright if that was the call's only
        # argument - for macro calls like test_required_fields(:foo) where
        # an empty call is meaningless, unlike a plain array that can stay
        # `[]`. whole_line_regex must match the entire call's line(s)
        # (through its trailing newline) and capture the arglist as group 1.
        def remove_arg_or_whole_call(content, whole_line_regex, token_regex, separator: ",")
          match = content.match(whole_line_regex)
          return content unless match

          new_inner = remove_list_element(match[1], token_regex, separator: separator)
          if new_inner.strip.empty?
            content.sub(whole_line_regex, "")
          else
            content[0...match.begin(1)] + new_inner + content[match.end(1)..]
          end
        end

        # A bareword hash key's value, for hash literals whose values aren't
        # otherwise predictable (factory defaults, test fixture params).
        # Matches lazily, stopping at the first point where only
        # whitespace stands between it and the next real delimiter (comma,
        # closing brace/bracket) - rather than matching greedily up to that
        # delimiter. For a non-last key, that's no different (the trailing
        # whitespace before the comma is still picked up by the \s* this
        # token gets combined with in remove_list_element). It matters for
        # the *last* key, which has no trailing comma to stop at: a greedy
        # match would consume the whitespace/newline/indentation separating
        # it from the closing brace as if it were part of the value, so
        # removing it dragged the brace up onto the previous line instead
        # of leaving the hash's formatting intact.
        #
        # \z is included alongside the delimiter class because both real
        # callers (system_test's @new_fields, controller_test's
        # create_params) apply this token against a regex capture group
        # that stops *before* the closing brace (e.g. /\{(.*?)\}/m's
        # match[1]) - for the last key, the brace this lookahead would
        # otherwise need isn't even present in the text being matched,
        # only end-of-string is.
        def hash_key_token(key)
          /#{Regexp.escape(key)}:\s*[^,}\]]*?(?=[ \t\n]*(?:[,}\]]|\z))/
        end

        def symbol_or_string_token(name)
          /(?::#{Regexp.escape(name)}\b|"#{Regexp.escape(name)}")/
        end

        def tp(key:, path:, locate:, remove:, optional: false)
          { key: key, path: path, locate: locate, remove: remove, optional: optional }
        end

        # === Touchpoint registry - one method per generated file, each
        # returning the touchpoint(s) applicable to this field. Called once
        # from build_touchpoint_registry. "Applicable" is decided here from
        # discovery (@kind/@is_enum/@required/@unique/@is_tagable/etc) -
        # entries aren't included at all when they wouldn't apply, rather
        # than included and expected to report not-found.

        def model_path
          Pathname.new(File.join(destination_root, "app", "models", "#{file_path}.rb"))
        end

        def model_touchpoints
          path = model_path
          points = []

          if @is_enum
            points << tp(
              key: :model_enum, path: path,
              locate: ->(c) { c.match?(/^[ \t]*enum :#{field_name}, Constants\..*?\.to_h(?:, prefix: true)?\n/) },
              remove: ->(c) { remove_whole_line(c, /^[ \t]*enum :#{field_name}, Constants\..*?\.to_h(?:, prefix: true)?\n/) }
            )
          end

          # ingress_protection is the only :ip field a model can ever have
          # (see ScaffoldHelper#process_fields' name check), so removing it
          # always removes the mixin too - never a shared include left
          # behind for some other field.
          if @is_ip
            points << tp(
              key: :model_ingress_protected, path: path,
              locate: ->(c) { c.match?(/^[ \t]*include IngressProtected\n/) },
              remove: ->(c) { remove_whole_line(c, /^[ \t]*include IngressProtected\n/) }
            )
          end

          if @kind == :association
            points << tp(
              key: :model_belongs_to, path: path,
              locate: ->(c) { c.match?(/^[ \t]*belongs_to :#{field_name}(?:, polymorphic: true)?(?:, optional: true)?\n/) },
              remove: ->(c) { remove_whole_line(c, /^[ \t]*belongs_to :#{field_name}(?:, polymorphic: true)?(?:, optional: true)?\n/) }
            )
          end

          if @kind == :attribute && @required
            points << tp(
              key: :model_validates_presence, path: path,
              locate: ->(c) { c.match?(/^[ \t]*validates :#{field_name}, presence: true\n/) },
              remove: ->(c) { remove_whole_line(c, /^[ \t]*validates :#{field_name}, presence: true\n/) }
            )
          end

          if @unique
            # Matches either uniqueness: true (unscoped) or uniqueness: {
            # scope: ... } (scoped, scalar or array) - whichever shape the
            # live validator actually produced (see discover_field).
            uniqueness_regex = /^[ \t]*validates :#{field_name}, uniqueness: .+\n/
            points << tp(
              key: :model_validates_uniqueness, path: path,
              locate: ->(c) { c.match?(uniqueness_regex) },
              remove: ->(c) { remove_whole_line(c, uniqueness_regex) }
            )
          end

          # A required association field's redundant model.rb validates
          # line (see field_removal_helper.rb discovery comment) can't be
          # told apart from "wasn't generated" via live reflection - so this
          # one touchpoint is discovered by probing for its own presence,
          # and marked optional (its absence is never an abort reason).
          if @kind == :association
            points << tp(
              key: :model_validates_presence_association, path: path,
              locate: ->(c) { c.match?(/^[ \t]*validates :#{field_name}, presence: true\n/) },
              remove: ->(c) { remove_whole_line(c, /^[ \t]*validates :#{field_name}, presence: true\n/) },
              optional: true
            )
          end

          # NOTE: every touchpoint below needs its own uniquely-named local
          # variables for its regex/token, never shared ones reassigned
          # across blocks - a lambda closes over the *variable*, not its
          # value at definition time, so a later block reassigning the same
          # name silently corrupts an earlier touchpoint's closure before
          # apply_removals ever calls it (confirmed the hard way: this
          # exact bug made model_ransackable_attributes's removal edit
          # IMPORTABLE_ATTRIBUTES's line instead of its own, with no error -
          # it's the single thing most worth not reintroducing here).
          ransack_array_name = @kind == :association ? "ransackable_associations" : "ransackable_attributes"
          applies_to_ransack = (@kind == :association && !@polymorphic) || ScaffoldHelper::SEARCHABLE_TYPES.include?(@classification_type)
          if applies_to_ransack
            ransack_array_regex = /def self\.#{ransack_array_name}\(auth_object = nil\)\n(.*?)\n[ \t]*end\n/m
            ransack_token = symbol_or_string_token(field_name)
            points << tp(
              key: :"model_#{ransack_array_name}", path: path,
              locate: ->(c) {
                m = c.match(ransack_array_regex)
                m && m[1].match?(ransack_token)
              },
              remove: ->(c) { remove_bracket_element(c, ransack_array_regex, ransack_token) }
            )
          end

          if @has_importable_attributes
            # %i[...] syntax, space-separated bare words - an association
            # field's FK carries the _id suffix there, same convention as
            # the permit list it replaces (confirmed: Tag::IMPORTABLE_ATTRIBUTES
            # has discipline_id/parent_id, not discipline/parent).
            importable_token_names = @kind == :association ? association_columns(field_name, @polymorphic) : [field_name]
            importable_array_regex = /IMPORTABLE_ATTRIBUTES = %i\[(.*?)\]/m
            importable_tokens = importable_token_names.map { |name| /\b#{Regexp.escape(name)}\b/ }
            # Optional for a polymorphic field: the generators no longer list
            # its columns in IMPORTABLE_ATTRIBUTES, but older models may.
            points << tp(
              key: :model_importable_attributes, path: path,
              locate: ->(c) {
                m = c.match(importable_array_regex)
                m && importable_tokens.all? { |token| m[1].match?(token) }
              },
              remove: ->(c) {
                importable_tokens.reduce(c) { |acc, token| remove_bracket_element(acc, importable_array_regex, token, separator: " ") }
              },
              optional: @polymorphic
            )
          end

          points
        end

        # === Migration - not a touchpoint (nothing to locate), but still
        # gated behind check_report! passing - see create_removal_migration_file.

        def migration_class_name
          "Remove#{field_name.camelize}From#{table_name.camelize}"
        end

        def migration_body
          lines = []
          if @index_exists
            columns = @index_columns.map { |c| ":#{c}" }.join(', ')
            columns = "[#{columns}]" if @index_columns.size > 1
            lines << "    remove_index :#{table_name}, #{columns} if index_exists?(:#{table_name}, #{columns})"
            lines << ""
          end
          if @kind == :association
            unique_reference = @unique && @index_columns.size == 1
            lines << "    remove_reference :#{table_name}, :#{field_name}, #{reference_options(@polymorphic, unique: unique_reference)}"
          else
            lines << "    remove_column :#{table_name}, :#{field_name}, :#{@sql_type}"
          end
          lines.join("\n")
        end

        # === Controller

        def controller_path_for_removal
          if @is_tagable
            Pathname.new(File.join(destination_root, "app", "controllers", *class_path, "#{singular_name}_extension.rb"))
          else
            Pathname.new(File.join(destination_root, "app", "controllers", "#{controller_file_path}_controller.rb"))
          end
        end

        def controller_touchpoints
          path = controller_path_for_removal
          points = []

          # When IMPORTABLE_ATTRIBUTES is present, the permit list lives on
          # the model instead (see model_importable_attributes_touchpoint) -
          # the controller's permit(*Model::IMPORTABLE_ATTRIBUTES) call has
          # no per-field token of its own to find, so checking it would
          # just be a permanent, meaningless MISSING.
          unless @has_importable_attributes
            permit_method = @is_tagable ? "tagable_params" : "resource_params"
            permit_tokens =
              if @kind == :association
                association_columns(field_name, @polymorphic).map { |column| /:#{column}\b/ }
              else
                [symbol_or_string_token(field_name)]
              end
            permit_regex = /def #{permit_method}\b.*?\.permit\((.*?)\)/m
            # Optional for a polymorphic field: the generators no longer
            # permit its columns, but older controllers may.
            points << tp(
              key: :controller_permit, path: path,
              locate: ->(c) {
                m = c.match(permit_regex)
                m && permit_tokens.all? { |token| m[1].match?(token) }
              },
              remove: ->(c) { permit_tokens.reduce(c) { |acc, token| remove_bracket_element(acc, permit_regex, token) } },
              optional: @polymorphic
            )
          end

          if @kind == :association && !@polymorphic
            line_regex = /^[ \t]*@#{field_name.pluralize} = policy_scope\(#{field_name.classify}\)\n/
            points << tp(
              key: :controller_setup_form_data, path: path,
              locate: ->(c) { c.match?(line_regex) },
              remove: ->(c) { remove_whole_line(c, line_regex) },
              optional: true # setup_additional_form_data is hand-editable free text, not a fixed template body
            )
          end

          points
        end

        # === Views

        def views_dir
          File.join(destination_root, "app", "views", controller_file_path)
        end

        def view_path(name)
          Pathname.new(File.join(views_dir, name))
        end

        def view_touchpoints
          points = []
          points.concat(form_view_touchpoints)
          points << header_view_touchpoint
          points << row_view_touchpoint
          points << show_view_touchpoint
          points << card_view_touchpoint
          points << index_search_touchpoint if ScaffoldHelper::SEARCHABLE_TYPES.include?(@classification_type) && @kind == :attribute
          points.compact
        end

        def form_view_touchpoints
          # A polymorphic owner is set from context, not chosen in the form.
          return [] if @polymorphic
          path = view_path("_form.html.erb")
          if @kind == :association
            # Spans all four lines of the association block as one unit -
            # the explanatory HTML comment, the options_from_collection_for_select
            # line, and the form_field(..._id, type: :select, ...) line -
            # see ScaffoldHelper's own form template for the exact shape.
            line_regex = /^[ \t]*<!--\s*@#{field_name.pluralize}\s+is\s+read\s+directly.*?-->\n[ \t]*<%\s*collection\s*=\s*options_from_collection_for_select\(@#{field_name.pluralize},.*?\n[ \t]*<%=\s*form_field\(f, :#{field_name}_id,.*?%>\n/m
            [tp(
              key: :view_form, path: path,
              locate: ->(c) { c.match?(line_regex) },
              remove: ->(c) { remove_whole_line(c, line_regex) }
            )]
          elsif @is_ip
            line_regex = /^[ \t]*<%=\s*render "shared\/ip_rating".*?%>\n/
            [tp(
              key: :view_form, path: path,
              locate: ->(c) { c.match?(line_regex) },
              remove: ->(c) { remove_whole_line(c, line_regex) }
            )]
          else
            line_regex = /^[ \t]*<%=\s*form_field\(f, :#{field_name}\b.*?%>\n/
            [tp(
              key: :view_form, path: path,
              locate: ->(c) { c.match?(line_regex) },
              remove: ->(c) { remove_whole_line(c, line_regex) }
            )]
          end
        end

        def header_view_touchpoint
          return nil unless ScaffoldHelper::INDEX_TYPES.include?(@classification_type) || @kind == :association
          path = view_path("_header.html.erb")
          # Match the field token anywhere inside a <th>...</th> line and
          # remove the whole line, rather than anchoring on the exact
          # sort_link(@q, :field) call shape - a <th scope="col"> attribute
          # or an explicit third label argument to sort_link (both
          # confirmed real, e.g. tags/_header.html.erb) don't change what's
          # being removed or where the line's boundaries are, so they
          # shouldn't make this unfindable. Greedy .* on both sides is safe
          # here since there's exactly one <th>...</th> per line.
          line_regex = /^[ \t]*<th\b.*:#{field_name}\b.*<\/th>\n/
          tp(
            key: :view_header, path: path,
            locate: ->(c) { c.match?(line_regex) },
            remove: ->(c) { remove_whole_line(c, line_regex) }
          )
        end

        def row_view_touchpoint
          return nil unless ScaffoldHelper::INDEX_TYPES.include?(@classification_type) || @kind == :association
          path = view_path("_row.html.erb")
          # Match the field token anywhere inside a <td>...</td> span and
          # remove the whole span, rather than anchoring on the
          # index_attribute(row, :field) helper call - confirmed real
          # (tags/_row.html.erb never adopted the helper at all, e.g.
          # <td><%= row.service %></td>) so requiring that call shape made
          # every field in that file unfindable. \b#{field_name}\b matches
          # equally whether the field is referenced as :field, row.field,
          # or bare - the surrounding punctuation doesn't matter. Some
          # <td> blocks span multiple lines (e.g. notes, further down in
          # the same file) - (?:(?!<\/td>).)*? with /m stops the match from
          # crossing into a different <td>'s own closing tag while still
          # allowing it to cross a newline within the same one.
          line_regex = /^[ \t]*<td\b[^>]*>(?:(?!<\/td>).)*?\b#{field_name}\b(?:(?!<\/td>).)*?<\/td>\n/m
          tp(
            key: :view_row, path: path,
            locate: ->(c) { c.match?(line_regex) },
            remove: ->(c) { remove_whole_line(c, line_regex) }
          )
        end

        def show_view_touchpoint
          path = view_path("show.html.erb")
          if @kind == :association
            line_regex = /^[ \t]*<%=\s*show_association\(@#{singular_name}, :#{field_name}\)\s*%>\n/
          else
            return nil if @column_type == :binary
            line_regex = /^[ \t]*<%=\s*show_attribute\(@#{singular_name}, :#{field_name}\b.*?%>\n/
          end
          tp(
            key: :view_show, path: path,
            locate: ->(c) { c.match?(line_regex) },
            remove: ->(c) { remove_whole_line(c, line_regex) }
          )
        end

        def card_view_touchpoint
          path = view_path("_card.html.erb")
          if @kind == :association
            line_regex = /^[ \t]*<%=\s*show_attribute\(#{singular_name}, :#{field_name}, type: :association\)\s*%>\n/
          else
            return nil if @column_type == :binary
            line_regex = /^[ \t]*<%=\s*show_attribute\(#{singular_name}, :#{field_name}\b.*?%>\n/
          end
          tp(
            key: :view_card, path: path,
            locate: ->(c) { c.match?(line_regex) },
            remove: ->(c) { remove_whole_line(c, line_regex) }
          )
        end

        def index_search_touchpoint
          path = view_path("index.html.erb")
          block_regex =
            if @classification_type == :enum
              /^[ \t]*<%=\s*enum_search_select\(f, [\w:]+, :#{field_name}\) %>\n/
            else
              /^[ \t]*<%=\s*f\.search_field :#{field_name}_cont,.*?%>\n/m
            end
          tp(
            key: :view_index_search, path: path,
            locate: ->(c) { c.match?(block_regex) },
            remove: ->(c) { remove_whole_line(c, block_regex) }
          )
        end

        # === Factory

        def factory_path
          Pathname.new(File.join(destination_root, "test", "factories", "#{controller_file_path}.rb"))
        end

        def factory_touchpoints
          # A polymorphic owner has no factory default.
          return [] if @polymorphic
          path = factory_path
          if @kind == :association
            line_regex = /^[ \t]*association :#{field_name}\n/
          else
            line_regex = /^[ \t]*(?:#{field_name} \{.*?\}|sequence\(:#{field_name}\) \{.*?\})\n/
          end
          [tp(
            key: :factory, path: path,
            locate: ->(c) { c.match?(line_regex) },
            remove: ->(c) { remove_whole_line(c, line_regex) }
          )]
        end

        # === Model test

        def model_test_path
          Pathname.new(File.join(destination_root, "test", "models", "#{file_path}_test.rb"))
        end

        def model_test_touchpoints
          path = model_test_path
          points = []
          token = symbol_or_string_token(field_name)

          if @required
            macro = @kind == :association ? "test_required_associations" : "test_required_fields"
            required_line_regex = /^[ \t]*#{macro}\((.*?)\)\n/m
            points << tp(
              key: :model_test_required, path: path,
              locate: ->(c) {
                m = c.match(required_line_regex)
                m && m[1].match?(token)
              },
              remove: ->(c) { remove_arg_or_whole_call(c, required_line_regex, token) }
            )
          end

          if @unique
            # A scoped unique field's own entry is a field: [:scope, ...]
            # keyword pair, not the bare :field_name token every other
            # touchpoint here looks for (see @index_columns - more than
            # just the field's own column means it's scoped).
            unique_line_regex = /^[ \t]*test_unique_fields\((.*?)\)\n/m
            unique_token = @index_columns.size > 1 ? /#{Regexp.escape(field_name)}: \[.*?\]/ : token
            points << tp(
              key: :model_test_unique, path: path,
              locate: ->(c) {
                m = c.match(unique_line_regex)
                m && m[1].match?(unique_token)
              },
              remove: ->(c) { remove_arg_or_whole_call(c, unique_line_regex, unique_token) }
            )
          end

          if @is_enum
            line_regex = /^[ \t]*test_enum_field\(:#{field_name}, prefix: true(, constants_path: "[\w.]+")?\)\n/
            points << tp(
              key: :model_test_enum, path: path,
              locate: ->(c) { c.match?(line_regex) },
              remove: ->(c) { remove_whole_line(c, line_regex) }
            )

            # enum vs enum_translated isn't recoverable from Rails' own enum
            # metadata (see discover_field) - discovered here by probing
            # whether this field's symbol actually appears inside a
            # test_enum_translations(...) call, not pre-decided.
            translations_regex = /^[ \t]*test_enum_translations\((.*?)\)\n/m
            points << tp(
              key: :model_test_enum_translations, path: path,
              locate: ->(c) {
                m = c.match(translations_regex)
                m && m[1].match?(token)
              },
              remove: ->(c) { remove_arg_or_whole_call(c, translations_regex, token) },
              optional: true
            )
          end

          points
        end

        # === System test

        def system_test_path
          Pathname.new(File.join(destination_root, "test", "system", "#{controller_file_path}_system_test.rb"))
        end

        def system_test_touchpoints
          path = system_test_path
          token = symbol_or_string_token(field_name)
          points = []

          [["@index_fields", @kind == :association || ScaffoldHelper::INDEX_TYPES.include?(@classification_type)],
           ["@search_fields", ScaffoldHelper::SEARCHABLE_TYPES.include?(@classification_type) && @kind == :attribute],
           ["@show_fields", @kind == :attribute],
           ["@show_associations", @kind == :association]].each do |ivar, applicable|
            next unless applicable
            array_regex = /#{Regexp.escape(ivar)} = %i\[(.*?)\]/m
            points << tp(
              key: :"system_test_#{ivar.delete('@')}", path: path,
              locate: ->(c) {
                m = c.match(array_regex)
                m && m[1].match?(/\b#{field_name}\b/)
              },
              remove: ->(c) { remove_bracket_element(c, array_regex, /\b#{field_name}\b/, separator: " ") }
            )
          end

          unless @polymorphic
            new_fields_regex = /@new_fields = \{(.*?)\}/m
            points << tp(
              key: :system_test_new_fields, path: path,
              locate: ->(c) {
                m = c.match(new_fields_regex)
                m && m[1].match?(hash_key_token(field_name))
              },
              remove: ->(c) { remove_bracket_element(c, new_fields_regex, hash_key_token(field_name)) }
            )
          end

          if @is_tagable
            points << system_test_edit_attributes_touchpoint
          end

          points
        end

        # Not a deletion - @edit_attributes is chosen by a heuristic
        # (prefers a field named "notes", falls back to any remaining
        # string/text column) at generation time. If this field is the one
        # currently chosen, the line must be rewritten against the model's
        # *remaining* columns, not just have this field's mention stripped.
        def system_test_edit_attributes_touchpoint
          path = system_test_path
          line_regex = /^([ \t]*)@edit_attributes = (\{.*?\})\n/
          tp(
            key: :system_test_edit_attributes, path: path,
            locate: ->(c) { c.match?(line_regex) },
            remove: ->(c) {
              match = c.match(line_regex)
              next c unless match
              current = match[2]
              new_value =
                if current.match?(hash_key_token(field_name))
                  remaining = @model_class.columns.reject { |col| col.name == field_name }
                  chosen = remaining.find { |col| col.name == "notes" && col.type.in?(%i[string text]) } ||
                    remaining.find { |col| col.type.in?(%i[string text]) }
                  chosen ? "{ #{chosen.name}: \"Updated value\" }" : "{}"
                else
                  current
                end
              c[0...match.begin(0)] + "#{match[1]}@edit_attributes = #{new_value}\n" + c[match.end(0)..]
            }
          )
        end

        # === Controller test

        def controller_test_path
          Pathname.new(File.join(destination_root, "test", "controllers", "#{controller_file_path}_controller_test.rb"))
        end

        def controller_test_touchpoints
          return [] if @polymorphic
          path = controller_test_path
          create_params_regex = /def create_params\s*\{(.*?)\}\s*end/m
          key = @kind == :association ? "#{field_name}_id" : field_name
          [tp(
            key: :controller_test_create_params, path: path,
            locate: ->(c) {
              m = c.match(create_params_regex)
              m && m[1].match?(hash_key_token(key))
            },
            remove: ->(c) { remove_bracket_element(c, create_params_regex, hash_key_token(key)) },
            optional: true # create_params is a one-shot generated stub developers routinely hand-edit afterwards
          )]
        end

        # === Constants YAML (enum fields only)

        def constants_path
          file = @namespaced ? "#{class_path[0]}.yml" : "core.yml"
          Pathname.new(File.join(destination_root, "config", "constants", file))
        end

        def constants_touchpoints
          return [] unless @is_enum

          if shared_enum_field?
            # Never written under the model's own key at all (see
            # shared_enum_field?) - nothing to look for there, so that
            # touchpoint isn't included at all (matching this registry's
            # own "entries aren't included when they wouldn't apply"
            # philosophy). The shared enum's block itself only comes out
            # when this was the last model still declaring it - otherwise
            # other models still resolve Constants.shared_enums.#{field_name}
            # against it.
            return [] if other_model_shares_enum?
            enum_key_regex = /^([ \t]+)#{Regexp.escape(field_name)}:[ \t]*\n/
            enums_finder = ->(c) { c.match(/^shared_enums:[ \t]*\n/) }
            [tp(
              key: :constants_shared_enum_block, path: shared_enums_constants_path,
              locate: ->(c) { shared_sub_block_present?(c, enum_key_regex, parent_finder: enums_finder) },
              remove: ->(c) { remove_shared_sub_block(c, enum_key_regex, parent_finder: enums_finder) }
            )]
          else
            path = constants_path
            model_key_regex = /^([ \t]*)#{Regexp.escape(singular_name)}:[ \t]*\n/
            field_key_regex = /^([ \t]*)#{Regexp.escape(field_name)}:[ \t]*\n/
            [tp(
              key: :constants_enum_block, path: path,
              # Scoped to the model's own key block, not a bare search of the
              # whole file - a field whose enum is shared (see issue #21,
              # Constants.shared_enums.<name>) is never written under the model's
              # own key at all, so an unscoped search could otherwise match
              # a same-named key elsewhere in the file instead (another
              # model's identically-named
              # field) and wrongly report/remove that instead of correctly
              # finding nothing here.
              locate: ->(c) {
                m = c.match(model_key_regex)
                next false unless m
                block_end = block_end_offset(c, after_index: m.end(0), indent: m[1])
                c[m.end(0)...block_end].match?(field_key_regex)
              },
              remove: ->(c) { remove_nested_yaml_block(c, model_key_regex, field_key_regex, singular_name) }
            )]
          end
        end

        # Removes the field's own sub-block, found within the model's own
        # key block only (never a bare file-wide search - see
        # constants_touchpoints). If that empties the model's block
        # entirely, collapses it to "<model>: {}" - matching exactly what
        # insert_enum_constants itself writes for an enum-less model, so
        # removal stays idempotent with a fresh scaffold.
        def remove_nested_yaml_block(content, model_key_regex, field_key_regex, singular_name)
          model_match = content.match(model_key_regex)
          return content unless model_match

          model_indent = model_match[1]
          model_block_start = model_match.end(0)
          model_block_end = block_end_offset(content, after_index: model_block_start, indent: model_indent)

          field_match = content.match(field_key_regex, model_block_start)
          return content unless field_match && field_match.begin(0) < model_block_end

          field_block_end = block_end_offset(content, after_index: field_match.end(0), indent: field_match[1])
          new_content = content[0...field_match.begin(0)] + content[field_block_end..]

          model_match2 = new_content.match(model_key_regex)
          if model_match2
            model_block_start2 = model_match2.end(0)
            model_block_end2 = block_end_offset(new_content, after_index: model_block_start2, indent: model_match2[1])
            if new_content[model_block_start2...model_block_end2].strip.empty?
              new_content = new_content[0...model_match2.begin(0)] + "#{model_match2[1]}#{singular_name}: {}\n" + new_content[model_block_end2..]
            end
          end
          new_content
        end

        # === Locale YAML (models.yml - every field; enum_translated adds a
        # sibling pluralized sub-block)

        def locale_model_file(locale)
          if @namespaced
            Pathname.new(File.join(destination_root, "config", "locales", folder, locale.to_s, "#{locale}.#{class_path[-1]}.models.yml"))
          else
            Pathname.new(File.join(destination_root, "config", "locales", "core", locale.to_s, "#{locale}.models.yml"))
          end
        end

        # The model's own key appears twice in a models.yml file - once
        # under "models:" (with one:/other: children), once under
        # "attributes:" (with this field's own label line) - confirmed by
        # reading the real generated output, not assumed. Must anchor the
        # search to start after "attributes:", or it matches the wrong
        # occurrence.
        def locale_attributes_model_match(content)
          attrs = content.match(/^[ \t]*attributes:[ \t]*\n/)
          return nil unless attrs
          content.match(/^([ \t]*)#{Regexp.escape(i18n_model_scope)}:[ \t]*\n/, attrs.end(0))
        end

        def locale_touchpoints
          Locale.full_locales.flat_map do |locale|
            path = locale_model_file(locale)
            field_key_regex = /^([ \t]*)#{Regexp.escape(field_name)}:[ \t]*".*?"\n/

            # A shared field (see ScaffoldHelper#shared_label?: :ip, or
            # shared: true on any type) never gets a per-model label line
            # in the first place - its label lives in the top-level
            # attributes: key instead, shared with every other model that
            # has the same field, so it must not be touched just because
            # this one model's field is being removed (see the dedicated
            # touchpoint below for that, only for the last reference).
            # Always optional - not finding one here is never itself a
            # problem, whether that's because the label was shared or the
            # file was hand-edited since generation (in which case there's
            # equally nothing here to remove).
            points = [tp(
              key: :"locale_#{locale}_attribute_label", path: path,
              locate: ->(c) {
                m = locale_attributes_model_match(c)
                next false unless m
                block_end = block_end_offset(c, after_index: m.end(0), indent: m[1])
                c[m.end(0)...block_end].match?(field_key_regex)
              },
              remove: ->(c) {
                m = locale_attributes_model_match(c)
                next c unless m
                block_end = block_end_offset(c, after_index: m.end(0), indent: m[1])
                block = c[m.end(0)...block_end]
                c[0...m.end(0)] + remove_whole_line(block, field_key_regex) + c[block_end..]
              },
              optional: true
            )]

            # enum_translated's sibling pluralized block - discovered by
            # probing (see model_test_touchpoints' same reasoning), not
            # pre-decided, and optional for the same reason.
            plural_key_regex = /^([ \t]*)#{Regexp.escape(field_name.pluralize)}:[ \t]*\n/
            points << tp(
              key: :"locale_#{locale}_enum_translated_block", path: path,
              locate: ->(c) {
                m = locale_attributes_model_match(c)
                next false unless m
                block_end = block_end_offset(c, after_index: m.end(0), indent: m[1])
                c[m.end(0)...block_end].match?(plural_key_regex)
              },
              remove: ->(c) {
                m = locale_attributes_model_match(c)
                next c unless m
                model_block_end = block_end_offset(c, after_index: m.end(0), indent: m[1])
                block = c[m.end(0)...model_block_end]
                plural_match = block.match(plural_key_regex)
                next c unless plural_match
                sub_block_end = block_end_offset(block, after_index: plural_match.end(0), indent: plural_match[1])
                new_block = block[0...plural_match.begin(0)] + block[sub_block_end..]
                c[0...m.end(0)] + new_block + c[model_block_end..]
              },
              optional: true
            )

            # The shared enum's own value translations
            # (activerecord.attributes.enums.<name>) - only when this was
            # the last model declaring the shared enum (see
            # shared_enum_field?/other_model_shares_enum?); otherwise
            # other models still resolve human_enum_name against it.
            # Always the core locale file, even for a namespaced model -
            # see core_locale_model_file.
            if shared_enum_field? && !other_model_shares_enum?
              enum_key_regex = /^([ \t]+)#{Regexp.escape(field_name)}:[ \t]*\n/
              enums_finder = ->(c) { locale_enums_match(c) }
              points << tp(
                key: :"locale_#{locale}_shared_enum_values", path: core_locale_model_file(locale),
                locate: ->(c) { shared_sub_block_present?(c, enum_key_regex, parent_finder: enums_finder) },
                remove: ->(c) { remove_shared_sub_block(c, enum_key_regex, parent_finder: enums_finder) }
              )
            end

            # The shared field-name label itself (top-level
            # attributes.<name>) - covers both a shared enum/
            # enum_translated field (shared: true dedupes the label right
            # along with the value set, so the two must agree on "last
            # reference") and a plain shared field (no enum involved,
            # which needs a different "still used elsewhere" signal - see
            # shared_label_field?/other_model_has_column?).
            last_shared_label_reference =
              if shared_enum_field?
                !other_model_shares_enum?
              else
                shared_label_field? && !other_model_has_column?
              end
            if last_shared_label_reference
              label_key_regex = /^([ \t]+)#{Regexp.escape(field_name)}:[ \t]*".*?"\n/
              attributes_finder = ->(c) { c.match(/^([ \t]*)attributes:[ \t]*\n/) }
              points << tp(
                key: :"locale_#{locale}_shared_label", path: core_locale_model_file(locale),
                locate: ->(c) { shared_sub_block_present?(c, label_key_regex, parent_finder: attributes_finder) },
                remove: ->(c) { remove_shared_sub_block(c, label_key_regex, parent_finder: attributes_finder) }
              )
            end

            points
          end
        end
    end
  end
end
