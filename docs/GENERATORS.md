# GENERATORS

## INTRODUCTION

The application Project Assistant (PA) provides shared functionality for all types of engineering design elements within a project. The tag is the linkage for all pertinent information about the element. The name 'tags' originated because identifying tags containing this core information were physically attached to the element. In this application, the tag model contains the core information about the element that is required for all tags across all disciplines. Detailed information about each element is stored in a tagable model, explained below.

### Tags

The tag model has the following database attributes:

* tag_number: it is a compound structure of prefix, serial number, and optional suffix. The prefix generally identifies the type of element that the tag represents. This structure is not universal but very common in engineering practice.
* service_description: a brief description of the function of the element.
* discipline: the engineering discipline to which the tag belongs.
* stage: the stage is a mechanism to allow grouping tags within a project. It can be used at the project's discretion. E.g. a project may use stages for different phases of construction.
* location: the physical location field also allows grouping of tags, and links to environment information.

The tag model provides the following functionality:

* full_tag: the prefix, serial number and suffix are combined to form the full tag, as a virtual field within the database. This enables direct searching of tags by full tag.
* loop_id: This is another virtual field, specifically intended for instrument tags grouping, comprising just the measured value (prefix first character) and serial number.
* prefix_parts: this method parses the prefix into its constituent parts, based on the prefix schema defined in the discipline.
* hierarchy: tags can be associated in a parent-child hierarchy for grouping or other purposes. Tag locations can also be associated in their own parent-child hierarchy, allowing variable granularity of location information.

### Disciplines

* Engineering disciplines connect tags to their associated engineering data.
* Each project has its own set of disciplines, allowing some customization.
* New projects are seeded with disciplines from standard data, with a choice of which are required.
* Disciplines are used to group tags, documents and other elements.
* Disciplines link tags to tagables, which are grouped into discipline named modules (see below).
* Discipline related functionality includes:
  * Specify the schema of the tag prefixes in the discipline.
  * Specify the schema for document type codes.
  * Specify the colour swatch for forms and tables, to provide users with a visual clue to their present work area.
  * Specify required roles for the RBAC system.
* Custom disciplines can be created, as required, and these can be copied from standard disciplines.
* Discipline names are translated using the i18n locales system. This requires fixed keys, so only the standard disciplines have translated names.

### Tagables

* The next level of information for tagged elements is referenced in this application as the tagable data. This is not engineering terminology, it is Rails conventional naming for delegated types (also for polymorphic associations, of which delegated types are a special case). Delegated type is a Rails database concept allowing disparate models to share common attributes.
* A note about spelling: Many sources claim that the correct spelling is taggable, including material written by DHH himself. However, tagable is the convention rails uses for a delegated type from tag, so we have gone with that rather than override convention.
* Different design element types will require different information. E.g. within the electrical discipline, a motor will require different information than a switchboard. Therefore, the application includes a Motor model and a Switchboard model, but those models both include tagable, so they have all the functionality of the tag model as well.
* The tagable model can be considered as the datasheet for the element type. As such, the tagable model should incorporate the information required to specify the element for purchase.
* Electrical tagable models all require the same associated load data for analysing the network. This is stored in a demand model (it should be load but load is a core keyword in Ruby so demand has been chosen for internal representation - users should only see "load"). Demand also delegates to the tagable models as demandable, so electrical models are both tagable and demandable.
* [TODO] Process module under construction.

### Tagable Types

* As the application grows to cover more different design elements, the number of tagable types will grow significantly.
* Although the underlying models for different types of elements may not have much in common, the user actions associated with creating, editing, viewing and deleting them are very consistent.
* To avoid repetition of development effort, the tagable models have been abstracted where possible.
* Abstraction has been achieved to a large extent for controllers, policies, and their associated tests.

### Modules

* To manage the large number of tagable models that are required, they are stored in sub-folders of the main application.
* In Ruby on Rails terminology, the sub-folders become Ruby modules.
* Each core discipline has an associated module, which is also the name of the sub-folder.
* The module provides a "namespace" which is Rails terminology, meaning that names within the module must be unique, but can be the same as names in other modules.
* A generator is provided for creating all the file structure and editing the infrastructure required for a new module.
* Modules are one level deep: a model is either core (`Model`) or in a module (`ModuleName::Model`). A sub-discipline becomes its own top-level module. Every generator rejects a nested name such as `Electrical::Lighting::LightCct`.

### Generators

* A generator is a Rails feature that allows the developer to rapidly build an application based on repeating patterns of files and folders.
* The main benefits of using a generator are:
  * Consistent file structure and naming.
  * Correct initial file content.
  * Greatly reduced development time.
* Rails provides a number of generators for common tasks, such as creating a model, controller, or database migration. These are typically very primitive, providing only bare bones of an application.
* The Rails scaffold generator is more comprehensive, providing a full suite of model, migration, controller, routes, views and associated tests.
* This application's bespoke generators build models and infrastructure that meet the application standards and requirements.
* The generators are namespaced in the /lib folder under the application name ProjectAssistant. This prevents generator name clashes with other gems and rails standard generators.
* Generators comprise a sequence of instructions to create folders, create files from templates, or edit files. (They can also run migrations and all sorts of marvellous things, but the app's generators to date don't use these features.)
* Rails provides the facility to reverse a generator's action using the rails destroy command. Some points to consider about destroy:
  * Destroy bases its actions on the current generator file, so cannot properly destroy actions that are no longer in the generator, if it has been edited.
  * If the generator included a migration (whether run inside the generator or manually), be sure to rollback the migration before running destroy.
  * Destroy is not infallible, particularly on complex generators like those used in this app. Be sure to do a manual check after running destroy.
  * Destroy does not reverse file edits, or file creation by other than templates.
* Because `destroy` is unreliable for this app's generators (see above), the safe way to trial a generator and be able to cleanly retry is a git-based checkpoint, not `destroy`:
  1. Before running the generator, commit whatever you want to keep (hand corrections, a definition file, etc.) as a checkpoint:

     ```bash
     git add -A
     git commit -m "checkpoint before generator trial"
     ```

  1. Run the generator (`--pretend` first if you want to preview before committing to it for real).
  1. To revert back to the checkpoint, restore tracked files with a hard reset, then remove the generator's untracked output interactively rather than with a blind `-f`:

     ```bash
     git reset --hard HEAD
     git clean -i app/ test/ config/ db/migrate/
     ```

     `git reset --hard HEAD` only touches tracked files and resets them to the exact checkpoint commit - safe, since there's no merge involved and nothing is lost as long as the checkpoint has everything you want kept. **This also means: commit everything you want to keep before running it, including edits unrelated to the current generator trial - it resets the whole repository to the checkpoint, not just the files the trial touched.**

     `git clean -i` (interactive mode) lists every untracked file/directory under the given paths and lets you choose what to remove, rather than deleting blindly. Scoping it to the directories a generator actually writes to (`app/ test/ config/ db/migrate/`, adjust as needed) also means it physically can't touch unrelated untracked work sitting elsewhere in the repo.
  1. **Never run `git clean -f`/`-fd` without either `-i` or a prior `-n` dry run, and never run it unscoped (no paths) across the whole repo.** Untracked files have no git-based recovery path at all once deleted this way - not even `git fsck` can find them, since they were never staged.
* This procedure also works for correcting bugs found in a generator itself: clean the generator's output as above, edit the generator and associated test, commit the fixes, retry the generator. If the output still isn't right, reset-and-clean again - without needing `destroy` at all.

## MODULE GENERATOR

### Specification

* This generator will create the folders, files and edits required to add a new module.
* Specific requirements
  * The generator itself is reasonably self documented, refer to `lib/generators/project_assistant/module_generator.rb`.
  * Here is a more detailed specification:
    * The generator expects a single command line parameter, which it receives as the variable `name` via its NamedBase inheritance. This is the name of the module to be created.
    * The generator first checks for the existence of the folders and files it is about to generate. It only creates a new module: if any of them exist, it lists them and aborts before changing anything. With `--force` it regenerates the module instead, overwriting its files; the routes namespaces and the `tagable.yml` comment are only added where they're missing, so they aren't duplicated.
    * The folders created are:
      * `app/models/#{module_name}`
      * `app/controllers/#{module_name}`
      * `app/helpers/#{module_name}`
      * `app/policies/#{module_name}`
      * `app/views/#{module_name}`
      * `test/factories/#{module_name}`
      * `test/models/#{module_name}`
      * `test/controllers/#{module_name}`
      * `test/helpers/#{module_name}`
      * `test/policies/#{module_name}`
      * `test/system/#{module_name}`
      * `config/locales/#{module_name}`
      * `config/locales/#{module_name}/#{locale}` for each locale in `I18n.available_locales`
    * The files created are:
      * from template `lib/generators/project_assistant/module/templates/module.rb.erb`, to provide the module table name prefix, and any other functionality the module requires at the top level:
        * `app/models/#{module_name}.rb`
      * from template `lib/generators/project_assistant/module/templates/base.rb.erb`, to provide shared functionality for all models in the module:
        * `app/models/#{module_name}/base.rb`
        * This includes `self.required_role`, defaulting to `:designer` - the role required for content-modification actions on every model in the module (see `docs/ROLES_AND_PERMISSIONS.md`). A model that needs a different role (e.g. a catalog-type model like `CableType`, which needs `:custodian`) overrides `self.required_role` directly on itself, the same way `app/models/doc_type.rb` does - there is no separate method for this.
      * for each locale in `I18n.available_locales`, files with no content:
        * `config/locales/#{module_name}/#{locale}.#{module_name}.yml`
        * `config/locales/#{module_name}/#{locale}.#{module_name}.models.yml`
        * `config/locales/#{module_name}/#{locale}.#{module_name}.views.yml`
      * from template `lib/generators/project_assistant/module/templates/module.yml.erb`, to provide constants such as enum options for the module:
        * `config/constants/#{module_name}.yml`

    * The edits made are:
      * In `config/routes.rb`, the generator looks for a line containing `# INSERTION POINT 1 FOR MODULE GENERATOR` (in the discipline-nested routes section) and a line containing `# INSERTION POINT 2 FOR MODULE GENERATOR` (in the project-nested routes section), and inserts an empty namespace at each:

        ```ruby
        namespace :#{module_name} do
        end
        ```

        This is a ready-made home for any non-tagable, module-namespaced model's own routes (for example `Electrical::CableType`), added later by the scaffold generator or by hand. Tagable models need no route changes.

      * In `config/constants/tagable.yml`, after the line `tagable:` the following comment line is added, as the placeholder to define tagable models in the module:

        `# #{module_name}`

### Usage

* The module generator is used as follows:
  * Run the generator with the following command:

    ```bash
    rails g project_assistant:module <ModuleName>
    ```

  * `ModuleName` should be provided as CamelCase but will be converted to snake_case for file names and CamelCase for class or module names within the generator.
* If the module already exists, the generator lists what it found and aborts without changing anything. Running it again isn't a supported way to change a module. Only use `--force` when you're sure none of the module's existing files need to be kept, since it overwrites them.
* The generator will create the folders, files and edits required to add a new module. The generator output will show the files and edits created.
* The module generator creates a locale file folder, with files for each locale for models, views, and general translations. These files have their namespace keys set to empty hashes.
* The generator creates a base class for the module, which is used as the parent class for all models in the module. This base class is used to define shared behavior for all models in the module.
* The base class defaults the colour swatch to "app_theme". Set as required.
* The base class defaults the module discipline to the same name as the module. This is used in testing.
* The base class doesn't define label or long_label. Tagable models get both from their tag (see the Tagable concern); every other model defines its own.

## SCAFFOLD GENERATOR

A scaffold generator is provided to build a model with consistent structure and content matching the rest of the application, and facilitate rapid deployment. Tagable models are not built by this generator. Use `project_assistant:tagable` for those (see [Tagable Generator](#tagable-generator)).

The generator itself is reasonably self documented, refer to [scaffold_generator](../lib/generators/project_assistant/scaffold_generator.rb).

### Specification

#### Command Line

The generator shall be invoked using the rails generate command. The command line must include the generator name `project_assistant:scaffold`, and the model name as a Ruby class specifier in CamelCase - either bare (e.g. `Swatch`, for a core, non-namespaced model) or module-prefixed (e.g. `ChangeManagement::Request`). 

A list of arguments for the fields to be created can either be provided on the command line, or read from a definition file. Definition files must be YAML or Ruby format. By using a definition file, more complex information is easier to read, check and edit than with a long unformatted command line. Saving the definition file to revision history is useful.

**Important - option order**: `--nesting` (and any other `--option`) must come **after** the field arguments on the command line, not before. When options are placed before the field list, Thor's argument parsing silently drops every field that follows - the generator runs, reports the right nesting, but produces a model with none of the requested fields, with no error at all.

If a `--definition=filename` option is specified, the generator will look in folder `lib/generators/project_assistant/scaffold/definitions` for a file name as specified, with extension `.yml` or `.rb`. Name files as singular of the table name they will generate, this will ensure no name clashes.

For a namespaced model, the module must already exist, with its associated folders and files in place, before running the generator - always use the module generator first to ensure that structure is ready. A non-namespaced (core) model has no such prerequisite. Modules can't be nested (see [Modules](#modules)).

#### Nesting Options

The `--nesting` option selects the new model's relationship shape, and drives several generated details at once: the association added to the model, the policy/controller concern it's built against, and whether/where a route gets inserted. Valid values:

* `none` (the default): a plain, non-nested model with no automatic association. Use only for system wide resources. No route nesting; the route is inserted at the top-level "Insertion point for non-nested routes" marker in `config/routes.rb`.
* `project`: adds `belongs_to :project`. Policy is `ProjectResourcePolicy`-based; controller includes the `ProjectResourcesController` concern. Route inserted under the project-nested routes section. Example: ChangeManagement::Request is project nested.
* `discipline`: adds `belongs_to :discipline`. Policy is `DisciplineResourcePolicy`-based; controller includes the `DisciplineResourcesController` concern. Route inserted under the discipline-nested routes section. This is the shape most discipline-scoped, non-tagable models use (e.g. a model like `Document`).
* `tag` (not fully developed; will be built out when a model needs it): adds `belongs_to :tag`. Policy is `TagResourcePolicy`-based; controller includes the `TagResourcesController` concern. Route inserted under the tag-nested routes section. Use for a model that's linked to a tag but is not itself a tagable delegated type (e.g. `Electrical::Demand`).
* `document` / `issue` (not fully developed; will be built out when a model needs them): adds `belongs_to :document` / `belongs_to :issue` respectively. Route inserted under the corresponding nested routes section. Used rarely; verify the generated routes edit landed in the right place before relying on it, as these two nesting values are less exercised than the others.
* Tagable models are not built by this generator. Use `project_assistant:tagable` (see [Tagable Generator](#tagable-generator)).

#### Import Option

The `--import` flag (default false) adds import and export facilities to the model:

* Import from file: records can be imported from a spreadsheet, using the shared import wizard.
* Import from project: for `--nesting=discipline` only, selected records can be copied from another project the user has access to.
* Export: `--import` implies `--export` (see [Export Option](#export-option)), so a model loaded from a spreadsheet can always be exported back to one.

The option is only valid for `--nesting=project` or `--nesting=discipline`, and for `--nesting=project` the field list must also include a `discipline:references` field, because imported records are authorized against a discipline. Otherwise the generator shall abort.

When the option is selected, the generator shall also:

* create an importer for the model, mapping spreadsheet columns to the model's attribute fields. Association fields other than discipline are not mapped, and must be added by hand (see `Import::Cables` for a worked example).
* create the import view, and add the import button to the index view (see [Views](#views)).
* add the import and copy actions to the controller, and their routes (see [Routes](#routes)).
* add the import page title and header to the views translations.
* create starter tests for the importer, the import controller actions and the import system flow, with a sample spreadsheet file.
* complete all work listed under the `--export` option below.

#### Export Option

The `--export` flag (default false, and implied by `--import`) adds spreadsheet export of the index: the index's Export button downloads its records, with its current search applied, as an `.xlsx` file (see `app/controllers/concerns/exportable_resource.rb` and `app/services/export/spreadsheet.rb`).

The option is only valid for `--nesting=project` or `--nesting=discipline`, since an export is scoped to and authorized against the index's parent. Otherwise the generator shall abort.

When the option is selected, the generator shall:

* add `include Exportable` to the model, with an `export_row`: the id, every attribute field, and every association by its label (see [Model](#model)). A polymorphic association is written as two columns, its type and the record's `long_label`, and listed in `export_polymorphic_associations`: the type column is headed by the association's name and shows the translated model name, and the `long_label` column is headed by the association's name with "Label" (`exports.association_label`). Every model a polymorphic association can point to therefore needs a `long_label` (see the long_label rules in [DEVELOPER_NOTES](DEVELOPER_NOTES.md)).
* add the association fields, other than polymorphic ones, as the model's group-by columns (`export_group_by_keys`), so the Export button offers one sheet per value of each. A model with none gets a plain Export button. Enum fields are not added; list any that sort records into useful groups by hand.
* for `--nesting=project`, override `export_scope` so Document snapshots of the model take the project's records (as `Location` does).
* add `include ExportableResource` and its hooks to the controller (see [Controller](#controller)), and the export route (see [Routes](#routes)).
* add the Export button to the index view (see [Views](#views)).
* register the model in `config/constants/exportable.yml` (see [Constants](#constants)), so a Document's snapshots can be drawn from it.
* create a starter export controller test (see [Controller Tests](#controller-tests)).

Translations are not needed: the export's headings, enum values, polymorphic types and summary come from the model's existing translations and the shared `exports.*` keys.

#### Versions Option

The `--versions` flag (default false) adds version history to the model, so users can view the record as it was at any earlier version and restore it. It is opt in because not all models can usefully use version history.

When the option is selected, the generator shall:

* add `include PaperTrailHistory` and `has_paper_trail` to the model.
* add `include Versionable` and a `versioned_record` method to the controller, providing the `show_version` and `restore_version` actions.
* add the version routes (see [Routes](#routes)).
* add the version history pieces to the show view (see [Views](#views)).

Viewing a past version requires the policy's `history?` permission and restoring requires `restore?`, both inherited from `ApplicationPolicy`. The shared controller tests include version tests, which run only when the model includes `PaperTrailHistory`.

Without the option, the model has no paper_trail at all, and the controller limits `set_resource` to `show edit update destroy`, as there are no version actions.

#### Fields

The user shall specify the model's required attributes by providing a set of fields. Fields can be specified on the command line, or alternatively in a definition file.

When using command line input for fields, following the model name, all fields to be included in the model shall be listed with their type and options. Fields are separated by whitespace. Within a field specification, the name, type, and options are separated by colons with no spaces allowed.

When using a definition file for fields, the command line shall include the option: `definition=filename`. Note that the filename extension shall not be provided.

The accepted YAML file format is of the form:

```yaml
name: 
  type: string
  option:
  option:
```

Refer to [electrical_test.yml](../lib/generators/project_assistant/scaffold/definitions/electrical_test.yml) for an example of a YAML definition file.

The accepted Ruby file format is of the form:

```ruby
name: { type: :string, required: true }
```

Refer to [electrical_test_rb.rb](../lib/generators/project_assistant/scaffold/definitions/electrical_test_rb.rb) for an example of a Ruby definition file.

Fields are given either on the command line or in a definition file, never both: the generator shall abort if `--definition` is given together with field arguments. Any options (such as `--nesting` or `--import`) go after the fields.

* Names must be valid ruby identifiers.
* Types implemented shall be the standard rails types, with custom additions for this generator as listed below.
* Standard rails column types are: `:string, :text, :integer, :bigint, :float, :decimal, :datetime, :timestamp, :time, :date, :boolean, jsonb`. Rails' `:binary` type isn't supported: nothing displays, imports or exports it.
* The generator shall implement `:references` or `:belongs_to` types as associations between models. These should only be used on the belongs_to model. They shall add the foreign key field to the migration, and provide appropriate view links.
* The generator shall implement the custom `:enum` type to create an enumerated field. The generator shall set integer type in the migration, and shall create a framework for the enum in the model, views, and constants files for the module. The allowable values for the enum should be included as a list of keys as strings in the command line option, or in the definition file.
* The generator shall implement the custom `:enum_translated` type to specify an enumerated field (with translations). The generator shall set integer type in the migration, and shall create a framework for the enum in the model, views, and constants as for `:enum` type. In addition, the locales files for the module shall be edited with placeholders for the field name and option translations. The translations for the enum will need to be set manually after generation.
* "Flag options" don't require a value in the command line, their presence implies true and absence implies false. However, they do accept a valid boolean (true or "1", false or "0") as a value. When used in a definition file, a valid boolean is required to conform to the file's language.
  * The generator shall respond to the `:index` flag option. This is standard rails generator format. This option shall result in an index being added in the migration.
  * The generator shall respond to the `:uniq` or `unique` flag options, instead of `:index`. This option shall result in a unique index being added in the migration. For an association field the index is on its foreign key: unscoped, the `t.references` index itself is made unique (`index: { unique: true }`); scoped, the plain reference index is kept and a composite unique `add_index` is added on the foreign keys.
  * The generator shall respond to the `:required` flag option. This is not standard rails generator format but is less ambiguous than the `:null` option rails uses. It shall result in a presence validation in the model, and an associated model test. IMPORTANT: The `:required` option for association types is significant. With rails, :belongs_to defaults to required, but in the generator it will be set to optional unless :required is true.
  * The generator shall respond to the `:shared` flag option, for any field type. The field's attribute label shall be shared by all models, under the top-level `attributes.#{field[:name]}` locale key, instead of being written per model. For `:enum` and `:enum_translated` types, the enum keys shall also be shared, under `Constants.shared_enums.#{field[:name]}`, and the model's enum declaration shall reference it. If the shared label or enum already exists, it shall be reused unchanged; otherwise it shall be created, and `:keys` is then required for an enum.
  * The generator shall respond to the `:label` flag option, for any field type except `:references` and `:belongs_to`. At most one field can have it. The model's `label` returns that field, and `long_label` joins the nesting parent's `long_label` and `label` with the project's `label_separator` (with no nesting, `long_label` is `label`). `:label` doesn't imply uniqueness. With no `:label` field, the generator warns and generates neither method; the generated views call both, so the first page that needs them raises `NoMethodError` until they're defined by hand. The tagable and add_field generators reject `:label`: tagables get their labels from their tag, and add_field doesn't replace an existing model's `label`. remove_field doesn't check whether the field it removes is the one `label` returns.
  * The generator shall respond to the `:polymorphic` flag option, for `:references` and `:belongs_to` types only, and it can't be combined with `:valid` or `:unique`. Rails can't validate uniqueness on a polymorphic association name, so if needed, add `validates :<name>_id, uniqueness: { scope: :<name>_type }` and a unique index on `[:<name>_type, :<name>_id]` by hand. Records with no owner count as duplicates under that validation, so an optional field also needs `allow_nil: true`. It generates a polymorphic `belongs_to` with `_type` and `_id` columns (no foreign key constraint). The owner is set in code, not chosen in the form, so the columns aren't permitted (a posted `_type`/`_id` pair could point the record at any table's rows) and aren't listed in `IMPORTABLE_ATTRIBUTES`, and there is no form select, no factory default, no controller test param, and no ransack association or sort link. Copying a record never carries a polymorphic reference across (see `Copyable`). A required polymorphic field gets a generation warning: add an owner to the factory, or the generated tests will fail validation. The `has_many ..., as:` side on the owner models is added by hand, as for any other association.
* Value options require a value. In the command line, the option and value are separated by '='. In a definition file, the syntax must conform to the selected language.
  * The generator shall respond to the :valid option for all types. The value provided must be valid for the field's type. The value will be used to default the test factory, and also in controller tests.
  * The generator shall respond to the :keys option, but only for :enum and :enum_translated field types. The value shall be an array of strings. On the command line, there must not be any spaces between elements (space is the separator between fields). The array elements shall be used as the enum keys by adding them to the Constants structure. For :enum_translated type, they shall also be added to the model translation files.
  * The generator shall respond to the :precision and :scale value options, but only for :decimal and :float types. The values provided must be valid integers. The options shall be passed to the migration for :decimal types. They shall be passed to view helpers for display formatting.
  * The generator shall respond to the :units option, but only for :float and :decimal types. The value shall be coerced to string class, and passed to display helpers for formatting.
  * The generator shall respond to the :si option, but only for :float and :decimal types. The value shall be a valid boolean. The value shall be passed to display helpers for formatting.
  * The generator shall respond to the :step option, but only for numeric types :integer, :bigint, :float, and :decimal. The value must be a valid decimal, or `any`. The value shall be passed to form field helpers for implementing the step option on number_field tags. Without :step, a :decimal field's step comes from its :scale (scale 2 gives 0.01; with no :scale either, the field is rejected), and a :float field's step is `any`. :integer and :bigint fields keep the browser's default step of 1.
  * The generator shall respond to the :max and :min options, but only for numeric types :integer, :bigint, :float, and :decimal. The value must be a number the field's type can hold (a whole number for :integer and :bigint). The values shall be passed to form field helpers for the max and min attributes on number_field tags. The generator shall reject a :min greater than :max, and a :valid value outside them.

The generator shall first parse all arguments. If invalid names, types, or options are provided, a warning shall be issued listing the invalid arguments. The generator shall abort unless all names, fields and options are valid.

#### Folders

The generator shall create the views folder using the `controller_file_path` method from the NamedBase class, which provides the correct namespace if required:
  `app/views/#{controller_file_path}`

#### Files

The generator shall create these files:

##### Migration

* A database migration file to build the database table with the requested fields:
  * `db/migrate/#{timestamp}_create_#{table_name}.rb`

##### Model

* A model definition file including:
  * a `belongs_to` for every nesting value except `none`
  * enum declarations for any enum fields
  * belongs_to association declarations for any `:references`/`:belongs_to` fields
  * presence validations for any required fields
  * uniqueness validations for any unique fields
  * label and long_label public methods
  * ransackable attributes for searching and sorting all attributes
  * ransackable association appropriate for the nesting option, and also for any fields of type `:references`
  * with `--versions`, `include PaperTrailHistory` and `has_paper_trail`
  * with `--export`, `include Exportable`, `export_row`, `export_group_by_keys` where there are association fields, and for `--nesting=project` an `export_scope` override
  * `app/models/#{file_path}.rb`

##### Policy

* A policy file matching the nesting option's own policy pattern (see Nesting Options above):
  * `app/policies/#{file_path}_policy.rb`

##### Controller

* A controller file with the standard RESTful actions, plus the app's additional actions, deferring to the matching `*ResourcesController` concern, and safe parameters set to the defined fields:
  * `app/controllers/#{controller_file_path}_controller.rb`
* With `--versions`, the controller includes `Versionable`. Without it, the controller limits `set_resource` to `show edit update destroy`.
* With `--export`, the controller includes `ExportableResource`, adds `export` to its `set_parent` before_action, and defines `export_model_class`, `export_records` (the index's scope with its search applied, without pagination) and `authorize_export!` (`export?`, which the nesting's policy already provides).

No helper file is created.

##### Views

* A full suite of views built from templates and the specified fields:
  * `app/views/#{controller_file_path}/_form.html.erb`
  * `app/views/#{controller_file_path}/new.html.erb`
  * `app/views/#{controller_file_path}/edit.html.erb`
  * `app/views/#{controller_file_path}/index.html.erb`
  * `app/views/#{controller_file_path}/show.html.erb`
  * `app/views/#{controller_file_path}/_card.html.erb`
  * `app/views/#{controller_file_path}/_header.html.erb`
  * `app/views/#{controller_file_path}/_row.html.erb`
* The index view shall have a search field for each field in `SEARCHABLE_TYPES`: a text field (`<field>_cont`) for most types, and a selector (`enum_search_select`, filtering `<field>_eq` on the stored value) for `:enum` and `:enum_translated` fields. Enum columns sort by their label in the current locale (see `ApplicationRecord.enum`), so the header's ordinary `sort_link` needs no change.
* With `--import`, an import view:
  * `app/views/#{controller_file_path}/import.html.erb`
* With `--import`, the index view shall include an import button: a dropdown for import from file or from project for `--nesting=discipline`, a single import from file button for `--nesting=project`.
* The index view's action buttons shall end with the line `<%# Index action buttons - generator insertion point %>`, where the import generator adds an Import button to a model generated without `--import`.
* With `--export`, the index view shall include an Export button (`export_button`): a dropdown of the group-by columns where the model has any, otherwise a single button.
* For `--nesting=project` or `--nesting=discipline`, the show view shall include a copy button.
* With `--versions`, the show view shall include the version history card (`shared/versions`), and when a past version is shown, the historical banner and a restore button in place of the edit, delete, new and copy buttons.

##### Factories

* A factory file with fields defined (but no default values):
  * `test/factories/#{controller_file_path}.rb`

##### Model Tests

* A model test file with tests for required fields, unique fields and enum declarations:
  * `test/models/#{file_path}_test.rb`

##### Policy Tests

* A policy test file with setup, which defers tests to the matching resource_policy_test helper:
  * `test/policies/#{file_path}_policy_test.rb`

##### Controller Tests

* A controller test file with setup, which defers tests to the shared test-pattern helper matching the nesting option:
  * `test/controllers/#{controller_file_path}_controller_test.rb`
* With `--export`, a standalone export controller test: a download of the parent's records only, a refused group-by column and a refused user:
  * `test/controllers/#{controller_file_path}_export_test.rb`

##### System Tests

* A system test file with template content, which defers tests to the shared system-test-pattern helper matching the nesting option:
  * `test/system/#{controller_file_path}_system_test.rb`

#### Edits

* The generator shall make the following edits:

##### Routes

* One `resources :#{plural_name}` line shall be inserted into `config/routes.rb`, at the nested-routes section matching the nesting value (e.g. `--nesting=project` inserts just before `end # project nested routes`), or at the "Insertion point for non-nested routes" marker for `--nesting=none`. If the model is namespaced under a module and that module has its own `namespace :#{module_name} do ... end` block already present in the target section, move the newly-inserted routes into it by hand afterward for a tidier result - the generator itself always inserts flat, at the top level of the nesting section, not inside a module namespace.
* The routes for `--import` and `--versions` come from the route concerns defined at the top of `config/routes.rb`, added with a `concerns:` option on the `resources` line: `:importable` (`import`/`create_import`) with `--import`, plus `:copyable` (`copy`/`create_copies`) for `--nesting=discipline`, `:exportable` (`export`) with `--export`, and `:versionable` (`show_version`/`restore_version`) with `--versions`. One concern is written as a symbol (`concerns: :versionable`), several as a list (`concerns: %i[importable copyable versionable]`).
* If the expected marker/section is not found, the generator shall log an error message.
* The generator shall provide a success message if the file edit is completed.

##### Constants

* The generator shall look for the file `config/constants/#{module_name}.yml` (or `config/constants/core.yml` for a non-namespaced model). If found, a key shall be appended for defining any required model constants. Primarily, these are expected to be enum key definitions.
* If the model has no enum fields, the key shall be given an empty hash value rather than left bare (which would error on intialisation).
* If any enum fields (not with shared option) have been specified (either :enum or :enum_translated), the generator shall insert a key for each required field name, followed by the list of key values, each with numeric index:

```ruby
    #{field[:name]}:
      value0: 0
      value1: 1
      ...
```

   The generator shall issue a success message if the file edit is completed. If the file is not found, the generator shall log an error message.

* With `--export`, the model's full class name shall be added to `config/constants/exportable.yml`, directly under its module's comment (e.g. `# Electrical`), or under the `# Core` comment for a non-namespaced model. A missing comment is added at the end of the list. A model that is already listed is not added again.
* For each new enum field with the `:shared` option, the generator shall insert the field name and its keys under the `shared_enums:` key of `config/constants/shared_enums.yml`, in the same format. A shared enum that already exists there shall not be modified.

##### Translations

1. For each locale in I18n.available_locales, the generator shall edit the model translations file (`config/locales/#{module_name}/#{locale}/#{locale}.#{module_name}.models.yml` for a namespaced model, or `config/locales/core/#{locale}/#{locale}.models.yml` for a core model). This shall be done by using the `models` key as a marker, inserting the model name following the key, with an entry for one and other (plural). After the `attributes` key, the generator shall append a line for each field, with the field name and a dummy translation of "#{field[:name].humanize}". If a field is type :enum_translated, additional lines shall be appended with the plural of the field name as a key, and a line for each key. Example:

    ```yml
    en:
      activerecord:
        models:
          ...
          change_management/request: "Change Request"
        attributes:
          change_management/request:
            title: "Title"
            reason: "Reason"
            duration: "Duration"
            durations:
              permanent: "Permanent"
              trial: "Trial"
              temporary: "Temporary"
            ...
    ```

    Fields with the `:shared` option shall not be written to the model's own section. Instead, for each new shared field, the generator shall edit `config/locales/core/#{locale}/#{locale}.models.yml`: the label shall be appended under the top-level `attributes:` key (a sibling of `activerecord:`), and for an `:enum_translated` field, the keys shall be appended under `activerecord.attributes.enums.#{field[:name]}`. Shared labels and enums that already exist (checked in the `en` file) shall not be modified. Example:

    ```yml
    en:
      attributes:
        voltage_rating: "Voltage rating"
      activerecord:
        attributes:
          enums:
            rotation:
              cw: "Cw"
              ccw: "Ccw"
    ```

    The help and errors sections shall not be modified, these must be done manually if required.

    The generator shall provide a success message if the file edit is completed. If the file is not found, the generator shall log an error message.

1. For each locale in I18n.available_locales, the generator shall edit the matching views translations file, appending the model name at the end of the file, with the standard actions translations. Example:

    ```yml
        requests:
          index:
            title:            "Change Requests"
            header:           "Change Requests Schedule for %{scope_text}"
          edit:
            title:            "Edit Change Request"
            header:           "Edit Change Request %{label}"
          new:
            title:            "New Change Request"
            header:           "New Change Request in %{scope_text}"
          show:
            title:            "Change Request"
            header:           "Change Request %{label}"
    ```

    The generator shall provide a success message if the file edit is completed. If the file is not found, the generator shall log an error message.

### Usage

Usage is explained using the example used by the generator test, which covers all types and options. The generator can be run entirely from the command line, or using a definitions file. The choice is largely down to complexity of the target model. Using a definition file provides the added benefit of recording the "starting point" in git history.

#### Preparation

1. Before running this complex generator, it is strongly recommended to commit all changes to git, so there is a safe return point if things get messy. Generators can be partly reversed with destroy action, but this does not undo the edits made (in fact destroy repeats the edits), nor does it remove migrations because they are timestamped. The safest way for recovering is to use git.

1. The second and most important step is to make a list of all the model's attributes, determine their types, and record the options required. Include all the necessary fields required to specify items of the new type. Unless the model is very simple, it is recommended to use an editor to prepare either the command line or a definition file.

    * Field names must be valid ruby identifiers.

    * Each field requires a valid type, selected from:

      * string: use for short definitive text information, but always prefer an enum (see below) if the text should be constrained to accepted values.
      * text: use for descriptive information. The generator will not provide search or sort on text fields, though these can be added later if required.
      * integer and bigint: use integer for most applications, bigint for huge numbers. (Bigint is rails default for primary keys, but the generator handles associations separately.)
      * float: use for floating point numbers, typically engineering attributes that may be involved in calculations and span a wide range of values. Float values exhibit round off error. The generator provides :precision, :units and :si options for float type.
      * decimal: use for fixed point numbers, typically currency. Decimal values are precise to the specified precision and scale. The generator provides :scale and :precision, :units and :si options for float type.
      * datetime: use for a point in time (date and time). Stored in UTC and converted to the application's time zone (`config.time_zone`) when read. Prefer this over timestamp.
      * timestamp: an alias of datetime on PostgreSQL (same column type, `timestamp without time zone`, and dumped to schema.rb as `t.datetime`).
      * time: use for a time of day only, with no date. Rails returns it as a Time on the dummy date 2000-01-01.
      * date: use for a calendar date only, with no time.
      * boolean: use for switches. The form has a check box.
      * jsonb: use for additional user defined data fields, stored as JSONB in the database. The form provides a json editor locked to tree mode. The model accepts a JSON object or array, or JSON text for one (see `JsonbTextInput`); anything else fails validation.
      * enum: use for selection options. This is not a standard rails type, it is used by the generator to create an integer field in the database, with drop down select in the form. The generator accepts an array of allowed keys.
      * enum_translated: this is as for :enum type, but also with translations for the keys. The controller generated will build translated option key lists for form selectors, and the views will present translations rather than keys.
      * references: or belongs_to: use for associations. This type sets up the framework of a belongs_to association other than the nesting option.

    * Fields may also have options. Options are "flag options" or "value options". Flag options are boolean, and their presence determines the value of the boolean (when using command line arguments). Value options are of many types, but they are specified as a key/value pair. Available options are:

      * Flag options:
        * :index: use this option to implement a database index. This will greatly improve search and sort operations.
        * :uniq: or :unique: use one of these options instead of :index, if the field must be unique. It will ensure uniqueness at the database level, as well as in validation. Bare (or `=true`) means unscoped, project-wide uniqueness. A value - an association's name, or `[name1,name2]` for several (same array syntax as :keys) - scopes the uniqueness to those associations' columns instead, e.g. `unique=project` for uniqueness within a project. The association must be either another field in the same field list (a :references/:belongs_to field with that name) or the model's own --nesting value - no indirect/transitive associations (e.g. nesting: discipline does not make `unique=project` valid, even though a discipline belongs to a project); hand-edit the generated migration/model for a case like that.
        * :required: use this option for fields that must have a value set. Use carefully, as a record cannot be saved if it has a missing required field, which may degrade the user experience.
        * :shared is available to any field type. This option is boolean (present in the CLI for true, valid boolean value in the definition file).
          * Use it for a field that means the same thing on every model that has it (e.g. `voltage_rating`, `rotation`). Its label, and for an enum its keys, are then defined once and shared, instead of being repeated for each model.
          * For a shared enum that already exists (listed under `enums:` in `config/constants/core.yml`), give the same field name and omit :keys, e.g. `rotation:enum_translated:shared`.
          * For a new shared enum, :keys is required, e.g. `rotation:enum_translated:shared:keys=[cw,ccw]`.
          * For any other type, just add the flag, e.g. `voltage_rating:float:shared`.
      * :label option is used to designate one field as the label for the model.

      * Value options:
        * :valid is available to all types. The value provided must match the field type. For jsonb it must be a JSON object or array: in a definition file, the structure itself (e.g. `valid:` followed by indented `key: value` lines); on the command line, JSON text for an array (e.g. `valid=["a","b"]`), since the CLI's `:` separators rule out an object there.
        * :keys is only available for :enum and :enum_translated field types. The value must be an array of strings.
        * :precision and :scale are available for :float and :decimal types. The value must be a valid integer. They correspond to rails' options of the same name, and for :decimal types are enforced in the database.
        * :units is only available for :float and :decimal types. The value must be a string. It is appended to the value in views.
        * :si is only available for :float and :decimal types. The value must be a boolean. When true, the show views will scale the value to an engineering value between 1 and 1000, and use the scale to add the appropriate SI prefix to the units.
        * :step is only available for number types (:integer, :bigint, :float, :decimal). The value must be a decimal, or `any`. It is used for number fields on forms only. The browser rejects input that doesn't fall exactly on a step (counted from :min if set, otherwise from 0), and the spinner arrows move by the step. `any` accepts any value, but the arrows then move by 1. If omitted, a :decimal field uses the step its :scale allows (e.g. 0.01 for scale 2), and a :float field uses `any`.
        * :max and :min are only available for number types (:integer, :bigint, :float, :decimal). The value must be a number the type can hold (whole for :integer and :bigint). They are used for number fields on forms only: the browser rejects input outside them. :min can't be greater than :max, and a :valid value must lie between them.

1. Note that enum field option keys become class methods for the model, so have to be unique across the whole class, and may not include Ruby method names. "None" is an easy trap to fall into, but is a standard class method so cannot be used as an option. For this reason the generator adds the prefix option in the model definition.

1. The generator has dependencies in the folders structure, which should automatically be met if the module generator has been used for setting up the module (for a namespaced model). Refer to the module generator documentation to see what is expected, and check that all requirements are in place.

1. The generator uses the `SEARCHABLE_TYPES`/`INDEX_TYPES` constants in [scaffold_helper.rb](../lib/generators/project_assistant/shared/scaffold_helper.rb) to make assumptions on how to present the various field types. Only field types in `SEARCHABLE_TYPES` will have search fields on the index view. Only field types in `INDEX_TYPES` will appear in the index view. If these assumptions don't suit the model being generated, it is acceptable to edit these constants temporarily, but ensure they are restored when complete. For minor differences, it may be easier to edit the generated scaffold after the run, but be aware of the dependencies: test files need to match the code files.

1. With all the fields ready, it's time to prepare the command line.

#### Command with Definition File

If you have prepared a definition file, the command line is of the form:

```bash
rails generate project_assistant:scaffold ChangeManagement::Request --nesting=project --definition=change_management_request
```

By convention, the file should be named as the snake case of the new model's class name, but this is not presently enforced. The generator will look for the file name provided, with .yml or .rb extension. YAML takes precedence if both are there.

#### Command Line Arguments

You can type the command directly into a terminal, but if you are building a large complex model, it may be worth typing into an editor first, and paste it from there into the terminal window. This way, errors are more easily corrected.

Here is an example command line, using the generator test arguments in [electrical_test.txt](../lib/generators/project_assistant/scaffold/definitions/electrical_test.txt) (which ends with `--pretend`, so pasting it is always a dry run):

  ```bash
  rails generate project_assistant:scaffold Electrical::Test name:string:required:index:label:valid=Test_name description:text:valid=Test selector:enum:keys=[a,b,c]:valid=a status:enum_translated:keys=[alpha,bravo]:valid=bravo sort_order:integer:index:step=10:min=0:max=1000:valid=100:unique power:float:precision=5:units=W:si:step=0.1:min=-50.5:max=100:valid=2.2 ratio:float:step=any:valid=0.5 factor:float:valid=1.5 money:decimal:units=$:precision=7:scale=2:step=0.05:valid=5555.55 cost:decimal:precision=9:scale=3:valid=1.234 switch:boolean:valid=true birthday:date created:datetime flex_field:jsonb code:string:uniq=[parent,owner]:valid=AA shared_rating:enum_translated:shared:keys=[low,high]:valid=low shared_note:string:shared parent:references:required=false:unique=owner owner:belongs_to:required:unique subject:references:polymorphic --pretend
  ```
  
Note the limitations of the command line: no spaces allowed. This mainly affects string option values: you cannot have multi-word valid values. Also be sure there are no spaces in the enum value arrays. Note also the option-order requirement above: `--nesting` goes at the end, after every field argument.

#### Running the Command

If using guard for testing, it is probably better to exit before running the generator, as generation will create files that trigger lots of failing tests.

A reminder: commit work in progress to git (see above).

Run the generator command using the --pretend option (or simply -p) first. This will run through the generator checks and methods and report all the actions, without actually creating or editing files and folders. If there are errors in the name, nesting, or field specifications, they should get caught here. Inspect the output to ensure it is what you are expecting. When everything is clean, run the generator without the --pretend option.

#### Follow Up

1. If using guard for testing, it is probably better to exit before completing follow up, as some edits will trigger lots of failing tests.

1. In case any of the following checks reveal mistakes in the generator command line or definition file, it is probably easier to undo the generation and repeat. When this happens using a definition file, it is easy to lose track of the tweaks made to the file. To avoid this, first save the definition file outside git tracked folders, e.g. the tmp/ folder:

    ```bash
    cp lib/generators/project_assistant/scaffold/definitions/definition_file.yml tmp/definition_file.yml.bak
    ```

    Then, run:

    ```bash
    git reset --hard HEAD
    git clean -i app/ test/ config/ db/migrate/
    cp tmp/definition_file.yml.bak lib/generators/project_assistant/scaffold/definitions/definition_file.yml
    ```

    That last line restores the definition file to its latest tweaked state, undoing the part of the reset you didn't want. Now edit the definition file and generate again.

1. Open the model file (in our example app/models/change_management/request.rb).

    * Check that associations are correctly defined for :references and :belongs_to fields, and for the chosed nesting option (if any). The generator adds `belongs_to` statements. The generator assumes that the referenced class is in the same module as the generated model.
    * The generator adds the inverse `has_many ..., dependent: :destroy` to the nesting parent (Project, Discipline, Tag, Document or Issue). Change it to `has_one` if the parent can only have one. For :references and :belongs_to fields, add the inverse relation (has_many or has_one) to the referenced model yourself. Typically, the inverse relation for `belongs_to` should include `dependent: :destroy` or `dependent: :nullify`.
    * If the model is nested below a discipline and needs to be reached from Project or Discipline directly (e.g. `project.<models>`), add a through association by hand, e.g. `has_many :<table_name>, through: :disciplines` in Project, following the existing `tags`/`documents`/`cable_types` entries. The generator doesn't add these.
    * Check that any required :enum and :enum_translated type fields are specified as enum with reference to the constants defining the field options.
    * Check that the fields with :required option have presence validations.
    * Add any other validations required, such as range limits, numericality, format, etc.
    * The generator adds label and long_label public methods, as long as one field has the `:label` option. Ensure these methods meet requirements.
    * If no field had the `:label` option, define `label` and `long_label` public methods (see the label rules in [DEVELOPER_NOTES](DEVELOPER_NOTES.md)).
    * If the `ransackable_attributes` line is too long, split it after a comma for ease of reading.
    * Check that `ransackable_associations` meet requirements.

1. Open the module constants file (in our example config/constants/change_management.yml).

    * There should be a new key for the model (request: in our example)
    * For each enum field, there should be a line with the field name as key.
    * Indented under the field name, each option key should have a unique integer value.
    * Every enum option key becomes a class method on the model, so key names must be unique across all enums in the model. The generator adds the prefix: true option in the model definition, in order to ensure all methods are unique.
      * Note this prefix only affects the class method names, it doesn't change the values that are displayed in forms or views.
    * Save the model file and the module constants file.

1. Open the default locale file for models (in our example `config/locales/change_management/en/en.change_management.models.yml`).

    * Check that the model translation and all field translations are included as expected. The translations have been defaulted using Rails' `humanize` method, but they can be edited as required.
    * For any enum_translated fields, there should be a key for the options as plural of the field name, and a line for each option. Again, the translations are defaulted using Rails' humanize method.
    * Edit the translations for all locales (this can be deferred and passed to translators).
    * Save and close all the model translation files.

1. Open the default locale file for views (in our example config/locales/change_management/en/en.change_management.views.yml).

    * Check that the view translations are included as expected. The translations have been defaulted using Rails `humanize` method, but they can be edited as required.
    * In particular, the header for the index page should be checked to match group noun expectations for the model. For example, cables use schedule, instruments typically use index, others may use list, catalog, etc.
    * Edit the translations for all locales (this can be deferred and passed to translators).
    * Save and close all the view files.

1. Open the migration file (which should be the last migration created), in our example db/migrate/20251226040639_create_change_management_requests.rb.

    * Check all fields are included as expected.
    * Check index and uniq/unique options have been correctly implemented.
    * If there are any decimal fields, check the required precision and scale options are present.
    * Check that any references to existing tables are to the correct table name. For example, a model that belongs_to `widget` has the migration line
      `t.references :widget, foreign_key: true`
      However, if the referenced table does not exist yet, it will be better to create a new migration to add the reference later.
    * Other options are available, but not usually required. Refer to [http://api.rubyonrails.org/classes/ActiveRecord/ConnectionAdapters/SchemaStatements.html#method-i-add_column]
    * Save and close the migration file, then in a terminal, run `rails db:migrate`.

1. Open the factory file (in our example `test/factories/change_management/requests.rb`).

    * Check all fields are included as expected.
    * Ensure a valid value has been provided for all fields, as the factory setup is used in testing and tests will fail if no value is entered.
    * The generator warns about fields with no :valid value. Give each of them a factory default, otherwise tests comparing their values compare nil with nil.
    * Enter string values for enum keys, copied from the constants file but with string quotes added. Be sure to include a decimal point for float types. Note the factory template is a bit clever and if no valid option is provided for an enum type field, it defaults to the first key.
    * Save the factory file.
    * In the terminal, run `rails test test/factories_test.rb` and ensure there are no errors related to the present model.
    * Close the factory file.

1. Open the model test file (in our example `test/models/change_management/request_test.rb`).

    * Check that validations are tested for required fields.
    * Add tests for any other validations that have been added.
    * Add tests for any other model functionality required.
    * Save the model test file.
    * In the terminal, run the test (in our example `rails test test/models/change_management/request_test.rb`).
    * Clear any errors before proceeding, then close the model test file.

1. Unless the new model has special permissions requirements, the policy and policy_test files should not need editing.

    * Run the policy test (in our example `test/policies/change_management/request_policy_test.rb`).

1. Open the controller file for review.

    * This is the dedicated controller (in our example `app/controllers/change_management/requests_controller.rb`).
    If the safe params line (`resource_params`) is too long, insert new lines after commas as required so it is readable. Add any required additional functionality for form setup, create, or update in `setup_additional_form_data`/`after_create_hook`/`after_update_hook`.
       * If the safe params line is too long, insert new lines after commas as required so it is readable.
       * If the model has association fields, check that form setup includes building instance variables for the association collection, for use in select fields in the form. Any other model specific form setup goes here also.
       * If the model has other requirements (for example, a model whose create also builds child records), this can be built into `after_create_hook` and `after_update_hook`.
    * Save and close the controller file.

1. Open the routes file config/routes.rb.

    * The generator should have added one `resources :#{plural_name}` line for the new model. If the model is namespaced and its module already has its own `namespace :#{module_name} do ... end` block in the same routes section, it's tidier to move the generated line into that namespace list along with the module's other models, then remove the line the generator added. Save and close the routes file.

1. Open the controller test file (in our example `test/controllers/change_management/requests_controller_test.rb`).

    * The controller test has a method called `create_params` which sets the expected params from a form submission for testing. Check there is an entry for each field. Ensure that any field with the :required option has a valid value set.
    * The controller test has a method called `invalid_param` which sets up a failing test, to test controller validation failure paths. Set one parameter to an invalid state here. It could be setting a required field to nil, or out of range, or an enum to a value not included in the enum options.
    * The controller test has two methods called `update_attribute_name` and `updated_attribute_value` which are used for testing the controller update action. Set update attribute name to any suitable attribute, and set updated attribute value to anything valid other than the value set in the factory.
    * The controller test has a method called `setup_model_specific_data`. This is where setup code is placed for any additional testing outside the shared test-pattern helper's own tests. For example, a controller test for a model with child records can set up parent and child records here, as part of the additional functionality of the controller. Leave the method empty if no additional setup is required.
    * After the updated_attribute_value method, insert any additional tests for additional controller functionality.
    * Save the controller test file, then run the controller tests (in our example `rails test test/controllers/change_management/requests_controller_test.rb`).
    * Clear any errors before proceeding, then save and close the controller test file.

1. With the controller tests working, it is time to test the model in dev.

    * Start (or restart) the dev server.
    * Open a browser and navigate to local_host:3000.
    * Sign in as admin.
    * Navigate to an existing sandbox project.
    * Navigate to the discipline (or other scope) representing the new model's nesting. The new model should appear as expected in the app's navigation.
    * Navigate to the index view and check it is in order.
    * Navigate to the new form and build a new item.
    * Save the item, and you should be redirected to the show view.
    * Throughout this process, there may have been errors raised. Log them, and build a correction process.
    * Also through the process, there may have been parts of the model that didn't meet expectations. Log them, and build a correction process.
    * Depending on the complexity of change required, the correction process might entail using git to revert the whole generation, modify the arguments, and repeat the generation and checking process.

1. When any necessary corrections are complete, open the system test file (in our example `test/system/change_management/requests_system_test.rb`).

    * System tests are abstracted by nesting option, so all models sharing a nesting value follow the same basic tests.
    * The field sets in the system test are set up by the generator according to the `SEARCHABLE_TYPES`/`INDEX_TYPES` constants in [scaffold_helper.rb](../lib/generators/project_assistant/shared/scaffold_helper.rb). Any special field types will need to be coded in the provided hooks. For example, a model may have a float field that the form presents as a select. The generator doesn't know how this works, so the system test has to set that field specially.
    * If the model has features not tested by the standard tests, add tests for them in the system test file. For example, a model with child records has a number of related tests.
    * Save and close the system test file.
    * Run the system test.
    * As before, log any errors, build a correction process and apply it, if required.

Congratulations! The new model is now built and tested. Deployment from dev to production is covered elsewhere.

## TAGABLE GENERATOR

A tagable generator builds a tagable model: a delegated-type model (`include Tagable`) that serves as the datasheet for one type of tagged element. It is split out of the scaffold generator, since tagable models differ in shape and routing so much that the tagable option was requiring many split logic paths in the code and templates, it was deemed preferable to provide a separate generator.

### Specification

#### Command Line

The generator shall be invoked using the rails generate command. The command line must include the generator name `project_assistant:tagable` and the model name. The model name must be module-prefixed (e.g. `Electrical::Heater`); a core, non-namespaced tagable model is not supported.

A list of arguments for the fields to be created can either be provided on the command line, or read from a definition file, in the same format as the scaffold generator.

##### Options

1. The tagable generator only accepts the --definition option. Definition files live in `lib/generators/project_assistant/scaffold/definitions`, shared with the scaffold generator.

1. The other options for the scaffold generator are not relevant here. Nesting is built into tagables. Import is included for all tagables.

##### Fields

1. The tagable generator shall implement all fields as specified in the scaffold generator.

1. The tagable generator shall also implement the additional custom `:ip` type for an IEC 60529 ingress protection rating. This type is only implemented for the tagable generator; the scaffold generator has no case for it in its own templates, and shall reject a `:ip` field as a validation error.

   * The generator shall set string type in the migration.
   * In the form, the generator shall render the shared `shared/ip_rating` partial - two selects (first/second digit) combined into the field by the `ip-rating` Stimulus controller - instead of a plain text field.
   * The generated model shall include `IngressProtected` (see `app/models/concerns/ingress_protected.rb`), which validates the stored digits are each within `Constants.ingress_protection`'s own range, and provides `#ip_rating`/`#ip_rating_description` for display.
   * Views that display the value (index, show, card) pass `type: :ip` to `show_attribute`/`index_attribute`, which renders the decoded value (e.g. "IP65 - Dust tight, water jets") rather than the raw stored digits.
   * An `:ip` field must be named `ingress_protection`; the generator shall abort otherwise.
   * An `:ip` field's own attribute label is always shared (see the `:shared` option in the scaffold generator's [Fields](#fields)).

##### Example

Here is an example generate command for an electrical heater:

```bash
rails generate project_assistant:tagable Electrical::Heater heater_type:enum_translated:required application:enum_translated:required ingress_protection:ip sheath_temperature_max:float:units="deg C" power_density_min:float power_density_max:float sheath_material:enum_translated insulation_material:enum_translated:keys="insulation_material_other","no_insulation","ceramic","magnesium_oxide","mica","mineral","fluoropolymer","fiberglass" notes:text
```

Here is the same example using a definition file:

```bash
rails generate project_assistant:tagable Electrical::Heater --definition=electrical_heater
```

#### Files

The generator shall create similar files to the scaffold generator, but from the tagable templates:

* A migration: `db/migrate/#{timestamp}_create_#{table_name}.rb`
* A model: `app/models/#{file_path}.rb`, with `include Tagable`, enum declarations (with `prefix: true`), `belongs_to` for reference fields, presence and uniqueness validations, and ransackable attributes and associations, including `:tag, :tag_discipline, :tag_discipline_project`. It also has an `export_row` (the tag, its location and stage, every attribute field, and every association by its label, or a polymorphic one by its type and `long_label`, as for the scaffold generator's `--export` option) and `export_group_by_keys` of location and stage; add any enum that sorts records into useful groups. No policy file is created.
* A controller extension: `app/controllers/#{file_path}_extension.rb`, a singular name directly under the module folder, providing `setup_additional_form_data`, `after_create_hook`, `after_update_hook` and `tagable_params`. It is mixed into the shared `TagablesController`.
* Views: `app/views/#{controller_file_path}/` containing `index`, `_header`, `_row`, `show`, `new`, `edit`, `_form` and `_card`. The index view includes the New, Import (from file or from another project, via `import_button`) and Export buttons, ending with the same insertion-point line as the scaffold generator's. Every tagable is imported and exported through `TagablesController`, so there are no options for either.
* Import: the importer service `app/services/import/#{import_key}.rb` (attaching to an existing, unassigned tag, with a column for each attribute field), the import view `app/views/#{controller_file_path}/import.html.erb`, a sample spreadsheet `test/fixtures/files/import/#{table_name}.csv`, and starter service, controller and system tests. The model's `IMPORTABLE_ATTRIBUTES` lists its attribute fields and non-polymorphic association columns. Association columns are not mapped by the importer, and must be added by hand. The show view always includes version history, as for the scaffold generator's `--versions` option: the `Tagable` concern provides paper_trail, and `TagablesController` and the shared tagable routes provide the version actions.
* A factory: `test/factories/#{controller_file_path}.rb`, with transient `tag` and `discipline` attributes. A tag is created when none is given.
* A model test: `test/models/#{file_path}_test.rb`, including `TagableModelTests`.
* A controller test: `test/controllers/#{controller_file_path}_controller_test.rb`, including `TagableControllerTests`, with `tests TagablesController` and a `tagable_type` method.
* A system test: `test/system/#{controller_file_path}_system_test.rb`, including `TagableSystemTests`.

Not created: a policy (tagable models are authorized through `TagPolicy`, via their `tag`), a dedicated controller, a helper, or routes. The shared tagable routes already cover every tagable type.

#### Edits

* `config/constants/tagable.yml`: the model's full class name is added directly under its module's comment (e.g. `# Electrical`). If the module has no comment yet, one is added at the end of the list. A type that is already listed is not added again.
* `config/constants/exportable.yml`: the same, so a Document's snapshots can be drawn from the model.
* `config/constants/#{module_name}.yml`: a key for the model, with its enum values, as for the scaffold generator.
* Translations: the model and views files for each locale, as for the scaffold generator.
* Routes: none.

### Usage

#### Preparation

Prepare the field list as for the scaffold generator (see [Preparation](#preparation)). In addition:

1. To include ingress protection, add a field named `ingress_protection` with type `:ip`.
1. Include a `notes:text` field. Every tagable model has it, and the shared tagable system tests expect it.

#### Follow Up

1. Open the model file (in our example `app/models/electrical/heater.rb`).
    * For electrical tagable models with load information (most), add `include Electrical::Demandable` directly after `include Tagable`.
    * [TODO future: similar for process module].
    * Apply the same checks as for the scaffold generator (associations, enum prefixes, validations, ransackable lists).

1. Open the module constants file (in our example config/constants/change_management.yml).

   * There should be a new key for the model (test: in our example)
   * For each enum field that is not shared, there should be a line with the field name as key.
   * Indented under the field name, each option key should have a unique integer value.

1. If any new shared enum fields have been added, open the shared_enums.yml constants file, and check the new field has been inserted with the correct keys.

1. Save and close the model file, the module constants file, and the shared enums file.

1. Open the default locales file for the module's models (in our example, `config/locales/electrical/en/en.models.yml`).

   * Complete checks as per the scaffold generator guidance.

1. Open the default locales file for the module's views (in our example, `config/locales/electrical/en/en.views.yml`).

   * Complete checks as per the scaffold generator guidance.

1. Open the migration file (which should be the last migration created), in our example `db/migrate/20251226040639_electrical_heater.rb`.

   * Complete checks as per the scaffold generator guidance.
   * Run the migration with `rails db:migrate`, then check `db/schema.rb`.

1. Open the factory file (in our example `test/factories/electrical/heaters.rb`).

   * Complete checks as per the scaffold generator guidance.
   * In the terminal, run `rails test test/factories_test.rb` and ensure there are no errors related to the present model.
   * Close the factory file.

1. Open the model test file (in our example `test/models/change_management/request_test.rb`).

   * Complete checks as per the scaffold generator guidance.
   * For electrical models, if it is a demandable type (has load information), add `test_demandable_association`.
   * In the terminal, run the test (in our example `rails test test/models/electrical/heater_test.rb`).
   * Clear any errors before proceeding, then close the model test file.

1. Open the extension file (in our example `app/controllers/electrical/heater_extension.rb`), which is mixed into the shared `TagablesController`. There is no dedicated controller to review. Check `tagable_params`, and add any form setup or create and update behaviour to the hooks.

1. Open the controller test file (in our example `test/controllers/electrical/heaters_controller_test.rb`).

   * Follow the instructions as for the scaffold generator to set the required test params.
   * Save the controller test file, then run the controller tests (in our example `rails test test/controllers/electrical/heaters_controller_test.rb`).
   * Clear any errors before proceeding, then save and close the controller test file.

1. If the model is electrical and has load information, add the required linkages to the demands model.

   * Edit the [electrical constants file](../config/constants/electrical.yml) to include the new model: Under the key `loadable:` add a new line with the new model class.
   * Save and close the electrical constants file.
   * Edit the show view to include the load association: immediately before the tag association, add the following code:

   ``` ruby
              <!-- Demand -->
              <%= render 'electrical/demands/show_insert', object: @heater %>
   ```

   * Edit the header partial to include the demand column: add `<th scope="col"><%= t('activerecord.models.electrical/demand.one') %></th>` to the header immediately before the `links` column.
   * Edit the row partial to include the demand column: add `<td><%= object.demand&.name %></td>` to the row immediately before the `links` column.
   * Save and close the view files.

1. With the controller tests working, it is time to test the model in dev.

    * Start (or restart) the dev server.
    * Open a browser and navigate to local_host:3000.
    * Sign in as admin.
    * Navigate to an existing sandbox project.
    * Navigate to the discipline for the new model. The new model name should appear as expected in the discipline's navigation.
    * Navigate to the index view and check it is in order.
    * Navigate to the new form and build a new tag with the new model.
    * Save the tag, and you should be redirected to the show view.
    * Throughout this process, there may have been errors raised. Log them, and build a correction process. Follow the guidance for the scaffold generator.

1. When any necessary corrections are complete, open the system test file (in our example `test/system/electrical/heaters_system_test.rb`).

   * Follow the guidance for the scaffold generator.

Congratulations! The new model is now built and tested. Deployment from dev to production is covered elsewhere.

## IMPORT GENERATOR

A generator is provided to retrofit spreadsheet bulk-import support - see The Import Framework below for the underlying framework this generates code against - onto a model that **already exists** - built via the scaffold or tagable generator, or by hand.

The generator itself is reasonably self documented, refer to [import_generator](../lib/generators/project_assistant/import_generator.rb).

### The Import Framework

Bulk import of spreadsheet data (CSV, Excel `.xlsx`/`.xlsm`, OpenDocument `.ods`) is provided by a generic framework, not a one-off feature per model. It is optional - only add it to a model where bulk loading is a real user need.

* `Import::Base` is the abstract superclass every importable model's plugin extends. It provides the shared wizard mechanics: spreadsheet reading (via `Import::SpreadsheetReader`, any supported format), column-mapping suggestion, dry-run row building/validation, and deferred/self-referential reference resolution (e.g. a Tag's own parent reference).
* `Import::Committer` performs the actual commit once a batch has been reviewed, inside a transaction. A generic `InvalidRowsError` rescue means an unexpected per-row save failure surfaces as a friendly re-render rather than a raw 500 - see [DEVELOPER_NOTES](DEVELOPER_NOTES.md)'s Error Handling section ("Bulk import row errors") for how this is categorised.
* `Import::BatchesController` drives the shared wizard: upload -> (optional) worksheet selection -> column mapping -> dry-run review -> commit. A model's own controller only needs an entry point (`import`/`create_import` actions), added via the `Importable` concern.
* Two kinds of model can be imported:
  * **Plain models** (the discipline resources Tag, DocType and CableType, and the project-scoped Location) import directly - each row becomes a new record.
  * **Tagable models** (Motor, Heater, Cable, etc.) import via `Import::TagableBase`, which *attaches* each row to an already-persisted, unassigned Tag found by natural key (full_tag). It creates a Tag only when the batch's opt-in "create tags that don't exist" option is ticked and no tag matches. Expected workflow: bulk-import the Tag register first (`Import::Tags`, with `tagable_type` set, left deliberately unassigned), then bulk-import the type-specific detail columns, which resolve and attach to those tags. Optional Tag-level columns (Service, Stage, Location, Tag Notes) can also be set in the same pass, without ever overwriting an existing value with a blank cell.
* New model support is added via the `project_assistant:import` generator documented below (`--tagable` flag for tagable models), which scaffolds the importer service, view, locale entries, index-button injection, and starter tests - the same "generator first" convention as the scaffold and tagable generators.
* Bulk import is authorised the same way the single-record path already is (e.g. `TagPolicy#create?` for tagables) - it is not a separate authorization story.
* Row errors are shown to the user, so every message an importer adds is a translation key in every locale, under `import.*` (e.g. `import.tagable.*` for the errors `Import::TagableBase` adds). Tests assert the translated message (`I18n.t(...)`), not an English substring.
* An enum cell may hold the enum's key or its label in any locale (see `Import::Base#enum_key_for`), so a spreadsheet exported in one language imports back in any other.

### Specification

#### Prerequisites

Before running this generator, the target model must already have:

* For a plain discipline-resource model: a policy class that inherits `DisciplineResourcePolicy`. The generator validates this and aborts with a clear error if it doesn't. A tagable model (`--tagable`) has no policy of its own; it only needs to include `Tagable`.
* For a non-tagable model: an existing controller file, not yet including the `Importable` concern (the generator aborts if it's already there, to avoid double-injecting).
* For a tagable model: nothing controller/routes-wise is required - every tagable type shares the one `TagablesController` and its generic routes, already wired up once for the whole app.

#### Command Line

```bash
rails generate project_assistant:import Document
rails generate project_assistant:import Electrical::Motor --tagable
```

Options:

* `--tagable` (boolean, default false): target is a tagable model (delegated type, includes `Tagable`, no policy of its own). Skips controller and route injection entirely - see Prerequisites above. Without this flag, the generator assumes the plain "discipline resource" shape (policy `< DisciplineResourcePolicy`).
* `--discipline-association=NAME` (default: auto-detected): overrides the `has_many` association name on `Discipline` that points back at this model, for the rare case reflection can't resolve it automatically (e.g. an association name that doesn't match the model's own pluralized name).
* `--nesting=project,discipline` (default: both): comma-separated list of which route contexts to retrofit import into - `project`, `discipline`, or both. Ignored entirely for `--tagable` (no routes are touched either way).

#### Files

The generator shall create these files:

##### Importer Service

* The plugin class every dry-run/commit cycle actually runs, extending `Import::Base` (or `Import::TagableBase` for `--tagable`):
  * `app/services/import/#{import_key}.rb`
* Its `column_definitions` (or `own_column_definitions` for `--tagable`) is auto-derived from the model's own columns intersected with the host controller's own strong-params allowlist - marked with a `REVIEW REQUIRED` comment, since this is a starting point, not a finished mapping. Labels, aliases, and a `:coercer` for anything that isn't a plain string all need a human's judgement afterward.

##### View

* The upload entry-point view, deferring to the shared `import/_upload_form` partial:
  * `app/views/#{controller_file_path}/import.html.erb`

##### Fixture and Tests

* A minimal CSV fixture with the model's required columns, auto-filled with sample values (using each column's own presence/length validators to keep the values plausible):
  * `test/fixtures/files/import/#{import_route_key}.csv`
* Starter tests mirroring the pattern already proven out by hand for `Import::Electrical::Motors` (the reference implementation this generator's own output is verified against):
  * `test/services/import/#{import_key}_test.rb`
  * `test/controllers/#{controller_file_path}_import_test.rb`
  * `test/system/#{controller_file_path}_import_system_test.rb`

#### Edits

##### Controller (skipped entirely for `--tagable`)

* Mixes in `include Importable` right after the controller class line.
* Extends each of `require_project!`/`set_discipline`/`set_swatch`'s existing `before_action` registration to also cover `:import`/`:create_import`, rather than adding a second, independent registration for the same method name - Rails' callback system silently replaces an earlier registration under the same method name, confirmed directly, so a duplicate `before_action` line would never actually run for the new actions.
* Adds two private hook methods the `Importable` concern expects: `importer_key` and `authorize_import!`.

##### Routes (skipped entirely for `--tagable`)

* Adds the `:importable` route concern to the model's own `resources :#{plural}` line, in each nesting context selected by `--nesting`. An existing `concerns:` option is extended. A line naming several resources (`resources :a, :b, :c`) is split so only the target model gets the concern; if that line also has a block, it can't be split, and the generator stops with an error asking for the route to be added by hand.

##### Locales

* Adds an `import:` block (title/header, or title/header_discipline/header_project for a non-tagable, project-and-discipline-capable model) to each language's views locale file, anchored on the model's own existing top-level key.

##### Index view button

* Adds an Import button (`import_button`, conditional on `policy(...).import?`) to the model's own `index.html.erb`, on the lines above `<%# Index action buttons - generator insertion point %>`, which the scaffold and tagable index templates end their buttons with. A view with no such line (generated before it existed, or edited by hand) gets a notice to add the button by hand instead, and a view that already has an `import_button` is left alone. Models built by the tagable generator, or the scaffold generator with `--import`, already have import and don't need this generator.

### Usage

#### Preparation

1. Commit or otherwise safeguard current work first, same as for the scaffold generator - this generator edits several existing files in place.

1. Confirm the target model already meets the Prerequisites above. Run with `--pretend` first if unsure; every validation step reports a clear error and aborts before touching anything if something's missing.

1. Decide whether the model is a plain discipline-resource or a tagable delegated type, and pass `--tagable` accordingly.

#### Running the Command

Run with `--pretend` first, exactly as for the scaffold generator, to see every file it would create and every edit it would make without touching anything. When the output looks right, run again without `--pretend`.

#### Follow Up

1. Open the importer service file (in our example `app/services/import/documents.rb`).

    * The `own_column_definitions`/`column_definitions` method is only a starting point - review every label, add any `:aliases` a real spreadsheet header might realistically use, and add a `:coercer` for anything that isn't a plain string (see `Import::Electrical::Motors` for a worked example, including an enum coercer that normalizes case/spacing before matching an enum key). An enum's translated labels are already matched by the framework, in any locale, with no coercer needed.
    * If the generator flagged any non-discipline foreign keys as unresolved (printed at the end of the run), decide how each should be resolved - the generator never guesses at natural-key semantics for these. `Import::Cables` is a worked example: it resolves a cable type by code, and a polymorphic reference from a type column plus a long-label column, with a translated row error for each failure.
    * Translate any row error you add, in every locale (see The Import Framework above).

1. Add the suggested `IMPORTABLE_ATTRIBUTES` constant to the model (the generator prints the exact line to add, derived from the host controller's own strong params).

1. For a non-tagable model, open the controller file and confirm the injected `importer_key`/`authorize_import!` methods are correct, and that the extended `before_action` lists still make sense.

1. Open the generated view file, fixture, and three test files, and run each test file individually (per this project's own testing convention - never combine multiple files in one `rails test` invocation). Adjust the fixture/tests as needed - the generator's own auto-filled sample values are a starting point, not guaranteed to be meaningful for every model's own validations (e.g. an enum column needs a real key, not a generic placeholder string).

1. For `--tagable`, note that `Import::TagableBase` already provides two things for free, with nothing to add here: optional Tag-level columns (Service/Stage/Location/Tag Notes) that can also be set while importing, and an opt-in "create tags that don't exist" checkbox on the mapping page. Just be aware they're available on the generated import form.

1. Test the feature in dev: start the server, sign in, navigate to the model's own index view, and confirm the new Import button reaches the upload form, walks through mapping -> review -> commit, and lands back on the index view with the new/updated record(s) visible.

Congratulations! The model can now be bulk-imported from a spreadsheet.

## REMOVE FIELD GENERATOR

A generator is provided to remove one field from an existing scaffold- or tagable-generated model, reversing everything that generator wrote for it when the model was created. It is the mirror image of adding a field by hand: where the scaffold/tagable generators only ever insert new content at a fixed anchor, this one has to locate an existing field's declaration across every file it touches and remove just that, without disturbing anything else.

The generator itself is reasonably self documented, refer to [remove_field_generator](../lib/generators/project_assistant/remove_field_generator.rb) and [field_removal_helper](../lib/generators/project_assistant/shared/field_removal_helper.rb).

### Specification

#### Command Line

```bash
rails generate project_assistant:remove_field <Model> <field_name> [--force] [--pretend]
```

`Model` is a Ruby class specifier, bare or module-prefixed, the same as for the scaffold/tagable generators. `field_name` is the one attribute or association to remove - there is no type/option argument to supply, because the generator discovers everything it needs about the field itself (see Discovery below) rather than being told. `--pretend` (or `-p`) works exactly as for every other generator in this app: it runs the full check and reports every action, without writing anything.

#### Discovery

The generator never reads `model.rb` or `db/schema.rb` as text to decide what kind of field this is - it reflects on the real, loaded model class instead (`class_name.safe_constantize`, then `columns_hash`/`reflect_on_association`/`validators_on`/`defined_enums`). A model's own files can drift from exactly what the generator would have written (confirmed in this app - see `app/models/electrical/switchboard.rb`'s hand-reformatted `ransackable_attributes`), so text is never trustworthy as a *source of fact* about the field, only as a *target to search*. This distinction matters for enum fields in particular: Rails reports an enum-backed column's real `column.type` as `:integer` (or whatever the underlying DB type is), never `:enum` - the generator accounts for this explicitly so that an enum field's search/index classification doesn't silently differ from how it was originally generated.

A polymorphic association is discovered the same way (`reflection.polymorphic?`), and removed with its `_type` and `_id` columns, plus any permit or `IMPORTABLE_ATTRIBUTES` entries left from older generated code (these are optional, as current generators don't add them). It has no form select, factory line, controller test param or ransack entry to remove.

#### Verify-then-mutate

The generator always locates *every* applicable touchpoint first, and prints the complete result - every touchpoint, found or not - before deciding anything. It never stops at the first miss. By default, if any touchpoint couldn't be matched exactly as the scaffold/tagable generator would have produced it (most often because the file has been hand-edited since generation), nothing is written at all, and the report explains which touchpoint(s) blocked it. `--force` continues anyway: it removes everything that *did* match and leaves anything that didn't for you to finish by hand, with a warning naming each one. There is no partial state possible without `--force` - either every touchpoint matched and everything was removed, or nothing was.

Two things are never affected by `--force`, because they aren't "couldn't match a pattern" failures - they're "there is nothing to remove at all": the model/class not resolving, and the field name matching neither a column nor an association on it.

#### Touchpoints

The generator covers:

* **Model** (`app/models/#{file_path}.rb`): the `enum`/`belongs_to`/`validates :presence`/`validates :uniqueness` line, and the field's own entry in `ransackable_attributes` or `ransackable_associations`.
* **Migration**: not an edit - a new, timestamped file, `db/migrate/#{timestamp}_remove_#{field}_from_#{table}.rb`, with `remove_column`/`remove_reference` (and a `remove_index` guard if the column had one). Never runs `db:migrate` itself.
* **Controller** (`app/controllers/#{controller_file_path}_controller.rb`, or `app/controllers/#{file_path}_extension.rb` for a tagable model): the field's entry in the permit list, and - for an association field - its `setup_additional_form_data` collection-building line.
* **`IMPORTABLE_ATTRIBUTES`** (`app/models/#{file_path}.rb`): when a model centralises its permit list into this constant instead (see the Import Generator's Follow Up step 2, and `Tag`/`Electrical::Motor` for real examples), the generator removes the field from the constant's `%i[...]` array instead of checking the controller's permit list at all - there is nothing field-specific left in `params.require(...).permit(*Model::IMPORTABLE_ATTRIBUTES)` for the controller touchpoint to find.
* **Views** (`app/views/#{controller_file_path}/`): `_form.html.erb`, `_header.html.erb`, `_row.html.erb`, `show.html.erb`, `_card.html.erb`, and (for a searchable field) `index.html.erb`'s search input - a text field, or an `enum_search_select` selector for an enum. The header/row touchpoints match the field's own token anywhere inside the relevant `<th>...</th>`/`<td>...</td>` span, rather than requiring the exact `sort_link`/`index_attribute` helper call shape - a `<th scope="col">` attribute, an explicit label argument, or a bare `row.field` reference instead of the generated helper call don't change what's being removed.
* **Factory** (`test/factories/#{controller_file_path}.rb`), **model test** (`test/models/#{file_path}_test.rb`, including the `test_required_fields`/`test_unique_fields`/`test_enum_field`/`test_enum_translations` macro calls), **system test** (`test/system/#{controller_file_path}_system_test.rb`, including `@index_fields`/`@search_fields`/`@show_fields`/`@show_associations`/`@new_fields`, and - for a tagable model - a recompute of `@edit_attributes` if this field was the one its own heuristic had chosen), and **controller test** (`test/controllers/#{controller_file_path}_controller_test.rb`'s `create_params`).
* **Constants** (`config/constants/#{module_name}.yml` or `core.yml`, enum fields only): the field's own nested sub-block, collapsed to `#{model}: {}` if it was the model's last enum field - matching exactly what the scaffold generator's own constants edit produces for an enum-less model, so removal stays idempotent with a fresh scaffold.
* **Locales** (`config/locales/**/*.models.yml`, every field): the attribute label line, plus - for an `enum_translated` field - its sibling pluralized key block. Whether a given enum field is specifically `enum_translated` isn't recoverable from Rails' own enum metadata (both report identically via `defined_enums`), so this is discovered by probing for the sibling block's actual presence, not decided up front from discovery.

#### Known, genuine exceptions - not generator bugs

Several `MISSING` results turned out, on inspection, not to be fragile pattern-matching at all, but a field that genuinely isn't where the generator expects, for a real reason:

* **Curated field lists.** A model with many fields (a catalog/datasheet type especially) will often have its index/search/show field lists deliberately trimmed by hand after generation, to keep the index table and test coverage practical. A field missing from `@index_fields`/`@search_fields`/`@show_fields`/the view's own displayed columns, consistently, across every one of those places, is a sign of this - not a bug to report.
* **Fields shown outside the generic attribute list.** A field used to build a record's header/badge label (e.g. `Tag#service`, used in the show page's title) is deliberately excluded from the generic attribute display, since it's already shown elsewhere.
* **Bespoke test coverage.** A field can be tested through its own hand-written mechanism (a dedicated `@edit_attributes` entry plus direct `fill_in`/`assert_field` calls, for example) instead of the generic `@new_fields`/`@show_fields` hash/array - `Tag`'s own system test does this for `service`.
* **Models never actually built by either generator.** A controller/view predating both generators (`IssuesController`, `TagsController`'s own hand-evolved permit mechanism) won't match the generic shapes, consistently, across most or all of its touchpoints - this shows up as a large cluster of `MISSING` results together, not one or two isolated ones, and is a sign to treat the whole model as an exception rather than to chase it touchpoint by touchpoint.

A handful of isolated `MISSING` results, by contrast, usually means the file was hand-edited in some small way since generation (an extra validation option, a reformatted line) - `--force` is useful for that case.

### Usage

#### Preparation

1. Commit or otherwise safeguard current work first, same as for every other generator in this app - a mistaken `--force` run, or a migration generated against the wrong understanding of the field, is much easier to walk back from a clean checkpoint.

#### Running the Command

1. Run with `--pretend` first, always. Read the full report - every touchpoint prints, found or not, so there's no need to run it for real just to see what it would do.
1. If anything is `MISSING`, check it against the Known, genuine exceptions above before reaching for `--force` - a cluster of misses across most of the model's files usually means the model predates the generators entirely (see Tag, Issues); a field absent from `@show_fields`/an index view consistently across every touchpoint usually means it was deliberately curated out after generation. Either way, `--force` is the right tool once you've confirmed the reason, not a way to avoid looking.
1. If a `MISSING` touchpoint doesn't match any of those patterns - the field is genuinely still there in the generic shape you'd expect, just not matching - that's worth treating as a real gap in the generator's own pattern-matching, not something to paper over with `--force`.
1. Run again without `--pretend` once the report looks right.

#### Follow Up

1. Open the generated migration file (the last one created, under `db/migrate/`) and review it before running `bin/rails db:migrate` yourself - the generator never runs it automatically.
1. Run the model, controller, and system tests for the affected model, one file at a time (per this project's own testing convention), to confirm nothing downstream still refers to the removed field.
1. If `--force` was used, finish removing the field by hand from whatever touchpoints it skipped, using the warning it printed as the list.

Congratulations! The field has been removed, and the model's tests should confirm nothing was left behind.

## ADD FIELD GENERATOR

A generator is provided to add one field to an existing scaffold- or tagable-generated model, writing everything the scaffold/tagable generators would have written for it, had it been there from the start. It is the mirror image of the remove field generator: where that one locates a field's existing content and deletes it, this one locates a stable, always-present anchor in each file and inserts new content next to it.

The generator itself is reasonably self documented, refer to [add_field_generator](../lib/generators/project_assistant/add_field_generator.rb) and [field_addition_helper](../lib/generators/project_assistant/shared/field_addition_helper.rb).

### Specification

#### Command Line

```bash
rails generate project_assistant:add_field <Model> <field_spec> [--force] [--pretend]
```

`Model` is a Ruby class specifier, bare or module-prefixed, the same as for the scaffold/tagable/remove field generators. `field_spec` uses the same `name:type[:option=value]...` grammar as a scaffold definition's own field line - there is no separate syntax to learn. `--pretend` (or `-p`) works exactly as for every other generator in this app: it runs the full check and reports every action, without writing anything.

#### Validation

Three things are hard preconditions - checked before anything is touched, and `--force` has no effect on any of them:

* The model/class must resolve to a real, loaded `ActiveRecord::Base` subclass.
* The field name must **not** already exist as a column or association on it.
* The field spec must pass the same validation the scaffold generator's own field parsing applies: valid type, valid options for that type, `:ip` rejected as tagable-only. (This generator is not set up to add an :ip field to an existing tagable.) `:label` is also rejected: this generator doesn't replace an existing model's `label`.

One more hard precondition is specific to this generator: **`required:` without `valid:` is refused outright**, for an attribute field. A required field being added to a table that may already have rows needs an explicit value to backfill existing rows with before the column can be made `NOT NULL`, and this generator will not invent one. Add `:valid=<value>` to the field spec, or drop `:required` and enforce it going forward only. This check doesn't apply to a required *association* - see Touchpoints below for why.

A `:polymorphic` field (see the scaffold generator's field options) can't be combined with `valid:`, `unique:` or `required:` here: the owner can't be given as a value, so existing rows can't be backfilled.

#### Verify-then-insert

The generator always locates *every* applicable insertion point first, and prints the complete result - every touchpoint, found or not - before deciding anything. It never stops at the first miss. By default, if any insertion point couldn't be found (most often because a file has been hand-edited since generation in a way that moved or removed the anchor this generator looks for), nothing is written at all, and the report explains which touchpoint(s) blocked it. `--force` continues anyway: it inserts everything that *did* match and leaves anything that didn't for you to finish by hand, with a warning naming each one.

Insertion never tries to reproduce the scaffold generator's exact ordering within a section (a new `belongs_to` line may land after the model's own nesting association, rather than before it, the way the scaffold generator itself would place it). That ordering is purely cosmetic - nothing in Ruby, YAML, or ERB cares about it - so every touchpoint anchors on the nearest fixed, always-present marker and inserts immediately next to it.

#### Touchpoints

The generator covers the same nine file categories as the remove field generator, phrased as insertions:

* **Model** (`app/models/#{file_path}.rb`): the `enum`/`belongs_to`/`validates :presence`/`validates :uniqueness` line, and the field's own entry in `ransackable_attributes` or `ransackable_associations`.
* **Migration**: not an edit - a new, timestamped file, `db/migrate/#{timestamp}_add_#{field}_to_#{table}.rb`, with `add_column`/`add_reference` (and an `add_index` for `index:`/`unique:`). Never runs `db:migrate` itself. A required *attribute* field's migration backfills existing rows to its `valid:` value (quoted appropriately for the column type; for an enum field, resolved to its position in the field spec's own `keys:` list) before tightening with `change_column_null`, using `up`/`down` rather than `change` since that pair isn't safely reversible as one block. A required *association* never gets this treatment: the scaffold generator's own `create_table` migration never enforces `NOT NULL` on a reference's FK column either, required or not, so a required association here only ever drives the model-level `belongs_to` (no `optional: true`) - never a DB constraint, and so never needs a backfill value.
* **Controller** (`app/controllers/#{controller_file_path}_controller.rb`, or `app/controllers/#{file_path}_extension.rb` for a tagable model): the field's entry in the permit list, and - for an association field - its `setup_additional_form_data` collection-building line.
* **`IMPORTABLE_ATTRIBUTES`** (`app/models/#{file_path}.rb`): when a model centralises its permit list into this constant instead (see the Import Generator's Follow Up step 2, and `Tag`/`Electrical::Motor` for real examples), the generator adds the field to the constant's `%i[...]` array instead of touching the controller's permit list at all.
* **Views** (`app/views/#{controller_file_path}/`): `_form.html.erb`, `_header.html.erb`, `_row.html.erb`, `show.html.erb`, `_card.html.erb`, and (for a searchable field) `index.html.erb`'s search input - a text field, or an `enum_search_select` selector for an enum.
* **Factory** (`test/factories/#{controller_file_path}.rb`), **model test** (`test/models/#{file_path}_test.rb`, including the `test_required_fields`/`test_unique_fields`/`test_enum_field`/`test_enum_translations` macro calls - these only exist in the first place if some earlier field already needed them, so this touchpoint appends into an existing call when one's there, or writes a fresh one when it isn't), **system test** (`test/system/#{controller_file_path}_system_test.rb`, including `@index_fields`/`@search_fields`/`@show_fields`/`@show_associations`/`@new_fields`, and - for a tagable model - a conservative recompute of `@edit_attributes` only when it's still at its collapsed empty default and the new field qualifies, never overriding a developer's existing choice), and **controller test** (`test/controllers/#{controller_file_path}_controller_test.rb`'s `create_params`).
* **Constants** (`config/constants/#{module_name}.yml` or `core.yml`, enum fields only): the field's own nested sub-block, appended inside the model's existing top-level block - expanding a collapsed `#{model}: {}` back into a real block first, if this is the model's first enum field.
* **Locales** (`config/locales/**/*.models.yml`, every field): the attribute label line, plus - for an `enum_translated` field - its sibling pluralized key block. Unlike removal, which has to probe whether an existing enum field is specifically `enum_translated` (Rails' own enum metadata can't tell `enum` and `enum_translated` apart), this generator is told explicitly on the CLI, so there's nothing to probe for here.

### Usage

#### Preparation

1. Commit or otherwise safeguard current work first, same as for every other generator in this app.

#### Running the Command

1. Run with `--pretend` first, always. Read the full report - every touchpoint prints, found or not, so there's no need to run it for real just to see what it would do.
1. If anything is `MISSING`, it almost always means a file was hand-edited since generation in a way that moved or removed the anchor this generator looks for - `--force` is the right tool once you've confirmed that's the reason, not a way to avoid looking.
1. Run again without `--pretend` once the report looks right.

#### Follow Up

1. Open the generated migration file (the last one created, under `db/migrate/`) and review it before running `bin/rails db:migrate` yourself - the generator never runs it automatically.
1. If the field was `required:`, remember the migration only ever adds a *nullable* column (backfilled and tightened to `NOT NULL` only when `valid:` was given) - a required reference never gets a DB-level constraint at all, matching the scaffold generator's own behavior for references. If you need the DB itself to enforce it later, that's a deliberate, separate migration with a hand-chosen backfill value, the same way the real examples already in `db/migrate/` do it.
1. Run the model, controller, and system tests for the affected model, one file at a time (per this project's own testing convention), to confirm the new field behaves as expected.
1. If `--force` was used, finish adding the field by hand to whatever touchpoints it skipped, using the warning it printed as the list.

Congratulations! The field has been added, matching what the scaffold generator would have produced had it been there from the start.
