# test/generators/module_generator_test.rb
require 'test_helper'
require Rails.root.join('lib/generators/project_assistant/module_generator').to_s

module ProjectAssistant
  class ModuleGeneratorTest < Rails::Generators::TestCase
    tests ProjectAssistant::ModuleGenerator
    destination Rails.root.join('tmp/generators')
    setup :prepare_destination

    setup do
      @module_class = "ExistingModule"
      @module_name = @module_class.underscore
      @app_dirs = %w[controllers helpers models policies views]
      @test_dirs = %w[controllers factories models policies system]
      @locale_dirs = %w[models views]
      
      # Create necessary config files
      FileUtils.mkdir_p(File.join(destination_root, 'config'))
      File.write(File.join(destination_root, 'config', 'application.rb'), <<~RUBY)
        module TestApp
          class Application < Rails::Application
          end
        end
      RUBY

      # Create a clean routes.rb file for testing
      File.write(File.join(destination_root, 'config', 'routes.rb'), <<~RUBY)
        Rails.application.routes.draw do
          # INSERTION POINT 1 FOR MODULE GENERATOR
          
          resources :tags, shallow: true do
            # INSERTION POINT 2 FOR MODULE GENERATOR
          end
        end
      RUBY

      # Add tagable.yml setup:
      FileUtils.mkdir_p(File.join(destination_root, 'config', 'constants'))
      File.write(File.join(destination_root, 'config', 'constants', 'tagable.yml'), "tagable:\n")

    end

    test "generator runs without errors" do
      assert_nothing_raised do
        run_generator [@module_class]
      end
    end

    test "rejects a nested module name" do
      generator = ProjectAssistant::ModuleGenerator.new(
        ["#{@module_class}::SubModule"], {}, destination_root: destination_root
      )
      assert_raises(Thor::Error) do
        capture(:stdout) { generator.invoke_all }
      end
      assert_no_directory "app/models/#{@module_name}"
      assert_no_file "config/constants/sub_module.yml"
    end

    test "stops before changing anything when the module already exists" do
      run_generator [@module_class]
      routes_before = File.read(File.join(destination_root, "config", "routes.rb"))
      tagable_before = File.read(File.join(destination_root, "config", "constants", "tagable.yml"))

      generator = ProjectAssistant::ModuleGenerator.new([@module_class], {}, destination_root: destination_root)
      assert_raises(Thor::Error) do
        capture(:stdout) { generator.invoke_all }
      end

      assert_equal routes_before, File.read(File.join(destination_root, "config", "routes.rb"))
      assert_equal tagable_before, File.read(File.join(destination_root, "config", "constants", "tagable.yml"))
    end

    test "--force regenerates an existing module without duplicating its routes or tagable comment" do
      run_generator [@module_class]
      run_generator [@module_class, "--force"]

      routes_content = File.read(File.join(destination_root, "config", "routes.rb"))
      assert_equal 2, routes_content.scan(/namespace :#{@module_name} do\n\s*end/).size
      tagable_content = File.read(File.join(destination_root, "config", "constants", "tagable.yml"))
      assert_equal 1, tagable_content.scan(/^  # #{@module_class}$/).size
    end

    test "--force adds the namespace only where an insertion point's block lacks it" do
      routes_file = File.join(destination_root, "config", "routes.rb")
      File.write(routes_file, <<~RUBY)
        Rails.application.routes.draw do
          # INSERTION POINT 1 FOR MODULE GENERATOR
          namespace :#{@module_name} do
          end

          resources :tags, shallow: true do
            # INSERTION POINT 2 FOR MODULE GENERATOR
          end
        end
      RUBY
      FileUtils.mkdir_p(File.join(destination_root, "app", "models", @module_name))

      run_generator [@module_class, "--force"]

      routes_content = File.read(routes_file)
      assert_equal 2, routes_content.scan(/namespace :#{@module_name} do\n\s*end/).size
      assert_match(/# INSERTION POINT 2 FOR MODULE GENERATOR\n\s*namespace :#{@module_name} do/, routes_content)
    end

    test "creates all required directories and files" do
      run_generator [@module_class]

      # Test app directory structure - now under app/<dir>/<module_name>/
      @app_dirs.each do |dir|
        assert_directory "app/#{dir}/#{@module_name}"
        assert_file "app/#{dir}/#{@module_name}/.keep"
      end

      # Test test directory structure - now under test/<dir>/<module_name>/
      @test_dirs.each do |dir|
        assert_directory "test/#{dir}/#{@module_name}"
        assert_file "test/#{dir}/#{@module_name}/.keep"
      end

      # Test locale files with language folders and correct naming
      Locale.full_locales.each do |locale|
        lang = locale.to_s
        
        # Check language directory exists
        assert_directory "config/locales/#{@module_name}/#{lang}"
        
        # Check all YAML files exist directly in the language directory
        assert_file "config/locales/#{@module_name}/#{lang}/#{lang}.#{@module_name}.yml"
        assert_file "config/locales/#{@module_name}/#{lang}/#{lang}.#{@module_name}.models.yml" do |content|
          assert_match(/models:/, content)
          assert_match(/attributes:/, content)
          assert_match(/errors:/, content)
        end
        assert_file "config/locales/#{@module_name}/#{lang}/#{lang}.#{@module_name}.views.yml" do |content|
          assert_match(/#{@module_name}:/, content)
        end
      end

      # Test template files - base.rb is now under models/<module_name>/
      assert_file "app/models/#{@module_name}/base.rb"
      assert_file "app/models/#{@module_name}.rb" do |content|
        # table_name_prefix must be a quoted string, not bare Ruby code -
        # unquoted, it's an undefined local variable/method reference and
        # raises NameError as soon as the module is loaded.
        assert_match(/table_name_prefix\s*\n\s*'#{@module_name}_'/, content)
      end
    end

    test "updates routes with an empty module namespace at both insertion points" do
      run_generator [@module_name]
      routes_content = File.read(File.join(destination_root, 'config', 'routes.rb'))

      # Tagable models need no route changes at all (see TagableGenerator's
      # own routes_info step) - this just seeds a plain, empty namespace as
      # a ready-made home for any non-tagable, module-namespaced model's own
      # routes, added later by the scaffold generator or by hand.
      empty_namespace = /namespace :#{@module_name} do\n\s*end/
      assert_equal 2, routes_content.scan(empty_namespace).size
    end

    test "creates constants file" do
      run_generator [@module_name]
      assert_file "config/constants/#{@module_name}.yml" do |content|
        assert_match(/#{@module_name}:/, content)
      end
    end

    test "updates constants tagable.yml with module comment" do
      run_generator [@module_name]
      content = File.read(File.join(destination_root, 'config', 'constants', 'tagable.yml'))
      assert_includes content, "# #{@module_class}", "Should include module comment in tagable.yml"
    end

    test "creates a placeholder swatch matching the module's own name" do
      run_generator [@module_class]

      swatch = Swatch.find_by(name: @module_class)
      assert swatch.present?
      assert_equal "#f0f0f0", swatch.bg
    end

    test "does not duplicate or error on an existing swatch of the same name" do
      create(:swatch, name: @module_class)

      assert_nothing_raised do
        run_generator [@module_class]
      end
      assert_equal 1, Swatch.where(name: @module_class).count
    end

    test "does not create a swatch in --pretend mode, but still reports it" do
      # run_generator itself wraps execution in its own capture(:stdout),
      # discarding output before an outer capture could see it - calling
      # the generator directly instead, same as AddFieldGeneratorTest's
      # own run_add_field, is what lets this test see the real output.
      output = capture(:stdout) do
        ProjectAssistant::ModuleGenerator.new([@module_class], { pretend: true },
          destination_root: destination_root).invoke_all
      end

      assert_nil Swatch.find_by(name: @module_class)
      assert_match(/create.*Swatch: #{@module_class}/, output)
    end
  end
end