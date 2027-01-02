# lib/generators/project_assistant/module_generator.rb
require "rails/generators/named_base"

module ProjectAssistant
  class ModuleGenerator < Rails::Generators::NamedBase
    # No explicit `desc` here, deliberately - Rails::Generators::Base#desc
    # only falls back to reading the USAGE file (module/USAGE) when no
    # literal desc string has ever been set; an explicit desc call
    # permanently short-circuits that lookup. Confirmed directly by reading
    # the gem source after this generator's own USAGE file was silently
    # never showing up in --help.
    source_root File.expand_path('module/templates', __dir__)
    APP_DIRECTORIES = %w[controllers helpers models policies views]
    TEST_DIRECTORIES = %w[controllers factories models policies system]
    LOCALE_FILES = %w[models views]

    # Modules are one level deep, so a module name can't contain "::".
    def validate_name
      return if class_path.empty?

      say_status :error, "#{class_name}: modules can't be nested - use a single module name, e.g. #{class_path.first.camelize}", :red
      raise Thor::Error, "Aborting generator"
    end

    # The generator only creates a new module - running it again isn't a
    # supported way to change one. If any of the module's folders or files
    # already exist, it stops before changing anything, listing them, unless
    # --force is given (see edit_routes_file and update_tagable_file, which
    # then skip what's already there).
    def check_existing_structure
      paths_to_check = [
        # App directories
        *APP_DIRECTORIES.map { |dir| File.join("app", dir, singular_name) },
        # Test directories
        *TEST_DIRECTORIES.map { |dir| File.join("test", dir, singular_name) },
        # Module base model file
        File.join("app", "models", singular_name, "base.rb"),
        # Locales
        File.join("config", "locales", singular_name)
      ]

      existing = paths_to_check.select { |path| File.exist?(File.join(destination_root, path)) }
      return if existing.empty?

      if options[:force]
        say_status :force, "Module '#{singular_name}' already exists - regenerating it", :yellow
        return
      end

      existing.each { |path| say_status :exists, path, :red }
      say_status :error, "Module '#{singular_name}' already exists. Run with --force to regenerate it.", :red
      raise Thor::Error, "Aborting generator"
    end
      
    def create_module_structure
      # say_status :skip, "Skipping create_module_structure method for debugging", :blue
      # return
      # Create app folder structure with module subfolders
      APP_DIRECTORIES.each do |dir|
        dir_path = File.join(destination_root, "app", dir, singular_name)
        empty_directory(dir_path)
        keep_file = File.join(dir_path, ".keep")
        create_file(keep_file, verbose: false) 
      end

      # Create test folder structure with module subfolders
      TEST_DIRECTORIES.each do |dir|
        dir_path = File.join(destination_root, "test", dir, singular_name)
        empty_directory(dir_path)
        keep_file = File.join(dir_path, ".keep")
        create_file(keep_file, verbose: false) unless File.exist?(keep_file)
      end

      # Create locales folder
      dir_path = File.join(destination_root, 'config', 'locales', singular_name)
      empty_directory(dir_path)

      # Create locales subfolder for each full (non-region) language - a
      # region variant relies on I18n's fallback chain instead of its own
      # files (see config/locales/INTERNATIONALIZATION.md).
      Locale.full_locales.each do |locale|
        language = locale.to_s
        dir_path = File.join(destination_root, 'config', 'locales', singular_name, language)
        empty_directory(dir_path)
        
        # Create [locale].[singular_name].yml for general translations.
        # An empty hash, not a bare (nil) key, so the file is safe to
        # merge/access before any real content is added to it.
        general = File.join(dir_path, "#{language}.#{singular_name}.yml")
        create_file(general, <<~YAML) unless File.exist?(general)
          # General translations for #{singular_name} module in #{language}
          #{language}:
            #{singular_name}: {}
        YAML

        # Create activerecord translation file. models:/attributes:/errors:
        # are shared, global i18n namespaces across every module - a bare
        # (nil) key here would clobber every other module's entries on
        # merge, so these must be empty hashes, not bare keys.
        models = File.join(dir_path, "#{language}.#{singular_name}.models.yml")
        create_file(models, <<~YAML) unless File.exist?(models)
#{language}:
  activerecord:
    models: {}
    attributes: {}
    errors: {}
        YAML

        # Create views translation file
        views = File.join(dir_path, "#{language}.#{singular_name}.views.yml")
        create_file(views, <<~YAML) unless File.exist?(views)
# #{singular_name} views translations for #{language}
#{language}:
  #{singular_name}: {}
        YAML
      end
    end

    def create_module_files
      # Base model and module files
      template "base.rb.erb", "app/models/#{singular_name}/base.rb"
      template "module.rb.erb", "app/models/#{singular_name}.rb"
    end

    def edit_routes_file
      # Seeds an empty namespace at both insertion points (project-nested and
      # discipline-nested) - a ready-made home for any non-tagable,
      # module-namespaced model's own routes (e.g. Electrical::Circuit),
      # added later by the scaffold generator or by hand. Tagable models
      # need no route changes at all (every tagable type shares the generic
      # tagable routes, keyed by tagable_type - see TagableGenerator, which
      # no longer touches routes.rb either), so this no longer seeds any
      # tagable-specific sub-markers the way it once did.
      routes_file = Pathname.new(File.join(destination_root, 'config', 'routes.rb'))
      if routes_file.exist?
        routes_content = routes_file.read
        (1..2).each do |i|
          insertion_pattern = /^(?<indent>[ \t]*)(?<key># INSERTION POINT #{i} FOR MODULE GENERATOR)/
          if match = routes_content.match(insertion_pattern)
            if namespace_in_block?(routes_content, match)
              say_status :identical, "#{routes_file.relative_path_from(Rails.root)}: namespace :#{singular_name} at insertion point #{i}", :blue
              next
            end
            # Insert an empty module namespace after the insertion point comment
            insertion_text = "\n" + \
                      match[:indent] + "namespace :#{singular_name} do\n" + \
                      match[:indent] + "end\n"
            routes_content.sub!(insertion_pattern, match[0] + insertion_text)
          else
            say_status :error, "#{routes_file.relative_path_from(Rails.root)}: Insertion point #{i} not found", :red
          end
        end
        
        # puts "DEBUG: Writing routes file..."
        File.write(routes_file, routes_content) unless options[:pretend]
        say_status :update, "#{routes_file.relative_path_from(Rails.root)}: Add module routes", :green
      else
        say_status :error, "#{routes_file.relative_path_from(Rails.root)}: Not found", :red
      end
    end

    def edit_constants_file
      # say_status :skip, "Skipping edit_constants_file method for debugging", :blue
      # return
      template "module.yml.erb", "config/constants/#{singular_name}.yml"
    end

    def update_tagable_file
      # say_status :skip, "Skipping edit_tagable_file method for debugging", :blue
      # return
      tagable_file = Pathname.new(File.join(destination_root, 'config', 'constants', 'tagable.yml'))
      if tagable_file.exist?
        content = tagable_file.read
        if content.match?(/^  # #{Regexp.escape(class_name)}$/)
          say_status :identical, "#{tagable_file.relative_path_from(Rails.root)}: #{class_name}", :blue
          return
        end
        content.sub!(/^(tagable:\n)/, "\\1  # #{class_name}\n")
        tagable_file.write(content) unless options[:pretend]
        say_status :update, "#{tagable_file.relative_path_from(Rails.root)}: Add #{class_name}", :green
      else
        say_status :error, "#{tagable_file.relative_path_from(Rails.root)}: Not found", :red
      end
    end

    # Matches base.rb.erb's own Swatch.find_by(name: "<%= name %>") lookup,
    # so #swatch resolves to a real row as soon as the module exists -
    # colors are an obvious grayscale placeholder, left for a follow-up.
    #
    # The existence check runs even under --pretend (a read, not a
    # mutation) so the status message accurately says :create or :exists
    # either way - only the actual write is skipped, same as every other
    # pretend-aware step in this generator (e.g. edit_routes_file).
    def create_module_swatch
      if Swatch.exists?(name: name)
        say_status :exists, "Swatch: #{name} already exists, skipping", :blue
        return
      end

      unless options[:pretend]
        Swatch.create!(
          name: name,
          bg: "#f0f0f0",
          text: "#000000",
          form_bg: "#e0e0e0",
          form_field: "#d0d0d0",
          card_bg: "#f5f5f5",
          card_header_bg: "#e8e8e8",
          card_border: "#808080",
          badge_bg: "#c0c0c0",
          badge_text: "#202020",
          link_text: "#505050",
          link_hover: "#707070"
        )
      end
      say_status :create, "Swatch: #{name} (placeholder grayscale colors)", :green
      say_status :info, "Design real colors for the '#{name}' swatch and update its row.", :yellow
    end

    private

    # Whether the block an insertion point sits in (the lines at its indent,
    # up to the block's end) already has this module's namespace.
    def namespace_in_block?(content, match)
      indent = match[:indent]
      content[match.end(0)..].each_line.drop(1).each do |line|
        next if line.strip.empty?
        line_indent = line[/\A[ \t]*/]
        break if line_indent.length < indent.length
        return true if line_indent == indent && line.strip.start_with?("namespace :#{singular_name} do")
      end
      false
    end
  end
end