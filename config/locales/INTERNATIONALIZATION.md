# Rails Internationalization (i18n) Locales Structure

## Organization Guidelines

### Level 1

- A folder is provided for each module in the application.
- The core module is required, others are optional.

### Level 2

- Within each module folder, a folder is provided for each language implemented.

### Level 3

- Language conversion .yml files reside at level 3.
- Filenames should be prefaced by the language code.
- The only exception is that where translations are provided from an external source, they may keep the origin naming convention. (E.g. devise.en.yml, devise.km.yml)

#### Core Functions

- At level 3, the core application provides all translations for the core functions in a file named simply with the language code (e.g. core/en/en.yml, core/km/km.yml). Extension modules should not use these file names.
- Core functions are generally applicable to rails workflow, such as actions, views, menu items, etc.
- The core/xx/ folder also includes files for:
  - views: the [views.yml](core/en/en.views.yml) files include all translations that can be short-cut using the i18n system based on the rendering view's own path - see "Where a Translation Belongs" under Usage below for the full rule and how non-model views (roles, errors, import, ...) fit in alongside full CRUD resources.
  - models: the [models.yml](core/en/en.models.yml) files include the activerecord translations that rails and bootstrap use by default for validation messages, labels for fields, field help, etc.
  - a [devise.yml](core/en/en.devise.yml) file for translations required for the devise gem, externally provided. Translations are available for many languages at [devise wiki](https://github.com/heartcombo/devise/wiki/I18n) on github.
  - a [rolify.yml](core/en/en.rolify.yml) file for translations associated with the Role Based Access Control (RBAC) system.
  - a [discipline.yml](core/en/en.discipline.yml) file for translations of the "standard" disciplines.
  - a [prefix.yml](core/en/en.prefix.yml) file providing translations for the tag prefix schema and parsing system.
  - [compliance_strategy.yml](core/en/en.compliance_strategy.yml) and [workflow.yml](core/en/en.workflow.yml) files providing translations for the core workflow catalog available to all projects.

#### Extension Modules

- At level 3, extension modules should provide their own translation files for views, models, constants, special messages, and any other resources that require translations.

## Adding a New Module

- Copy and paste the dummy folder config/locales/new_module to locales, and rename it with the name of the new module.
- This simply provides a sub-folder for each language.
- Copy the xx/views.yml and xx/models.yml files from another module base language to set the format.
ALTERNATIVELY:
- Use the module generator rails g project_assistant:module new_module_name. This sets up the locales file structure ready for adding translations.
- Replace the content with the required attributes for the new module for the base language, ensuring the keys are consistent with the new code.
- Ensure that testing covers at least the key selection for the new code.
- Copy and paste the files to the other language folders and replace the translations without affecting the keys.

## Adding a New Language

- Use ISO 639 international language codes from [www.unicode.org/iso15924/iso15924-codes.html](https://en.wikipedia.org/wiki/List_of_ISO_639_language_codes).
- Edit [application.rb](../application.rb) to add the new language code to the I18n.available_locales array.
- Add an entry for it in [supported.yml](core/supported.yml): a `language:` display name, and a `flag:` code naming one of the flag icons in app/assets/svg/icons/flags. This is the only place a locale's flag is chosen - `app/helpers/application_helper.rb`'s `flag_code` helper reads it from here, so adding a locale never needs a Ruby code change.
- Be sensitive around flags, many language groups don't necessarily respect the national flag of the land where they live.
- Add the new language folder to each module folder.
- Copy all files from one of the existing languages to the new language, for each module.
- Rename the files with the new language code.
- Translate the content of the files without affecting the keys.
- Add an empty folder to config/locales/new for the new language, so it will be included when a new module is created.

## Adding a Region Variant of an Existing Language

- For a locale that only needs to override a handful of strings for a
  region (e.g. `en-AU` vs `en`), rely on I18n's own fallback chain instead
  of duplicating every file: a dash-separated locale tag automatically
  falls back to its base language (`en-AU` → `en`) when
  `config.i18n.fallbacks = true` is set - already the case in every
  environment.
- Add the region code to `I18n.available_locales` in
  [application.rb](../application.rb), same as a new language.
- Add its `language:`/`flag:` entry to [supported.yml](core/supported.yml)
  explicitly - these two keys are never left to fall back, or the region
  would silently show its base language's name/flag.
- Only add a real per-module override file for the region once there's an
  actual string that needs to differ - an empty region doesn't need one.

## File Structure

```plaintext
config/locales/
├── core/
│   ├── en/                 # English language
│   │   ├── en.yml          # Core translations (actions, menus, etc.)
│   │   ├── en.models.yml   # ActiveRecord model and attribute translations
│   │   ├── en.views.yml    # View translations - headers, tiles, messages
│   │   ├── en.discipline.yml # Discipline names and codes
│   │   ├── en.rolify.yml   # RBAC role translations
│   │   └── en.discipline.yml      # Discipline translations
│   │
│   ├── km/                        # Khmer language
│   │   ├── km.yml
│   │   ├── km.models.yml
│   │   ├── km.views.yml
│   │   ├── km.discipline.yml      # Discipline translations
│   │   ├── km.rolify.yml   # RBAC role translations
│   │   └── km.discipline.yml      # Discipline translations
│   │
│   └──> more languages
│
├── [module]/
│   ├── en/                         # English language for module
│   │   ├── en.[module].yml         # Module-specific translations if required
│   │   ├── en.[module].models.yml  # ActiveRecord model and attribute translations
│   │   ├── en.[module].views.yml   # View translations - headers, tiles, messages
│   │   └── (additional files if required)
│   │
│   ├── km/                         # Khmer language for module
│   │   ├── km.[module].yml         # Module-specific translations if required
│   │   ├── km.[module].models.yml  # ActiveRecord model and attribute translations
│   │   ├── km.[module].views.yml   # View translations - headers, tiles, messages
│   │   └── (additional files if required)
│   │
│   └──> more languages
│
└──> more modules
```

## Usage

### Where a Translation Belongs (en.models.yml vs en.views.yml vs en.yml)

All three files hold "core" (non-namespaced) translations, but each is
read by a different mechanism - deciding which one a new string belongs
in matters more than it looks.

- **`en.models.yml`** holds everything under `activerecord:` -
  model names (`activerecord.models.<model>`), field labels
  (`activerecord.attributes.<model>.<field>`), shared field labels, help messages
  (`activerecord.help.<model>.<field>`), and validation
  messages (`activerecord.errors.models.<model>.attributes.<field>.<key>`). There is also a top-level `attributes:` key (a sibling of `activerecord:`, not
  nested under it), which `human_attribute_name` falls back to when no
  model-specific key exists. This is used for labels that are genuinely shared across models, such as `ingress_protection` or `pressure_units`.
  - Translations in activerecord are read implicitly by Rails/ActiveModel helpers -
    `model_name.human`, `human_attribute_name` (which `bootstrap_form`
    calls automatically for labels), and the default validation-message
    lookup.
  - They can also be read by an explicit `t("activerecord...")` call
    written directly in model or view code.
- **`en.views.yml`** holds translations resolved by Rails' implicit "."
  lookup (`t(".key")`), which resolves relative to the *rendering
  view's own virtual path* - e.g. a view at
  `app/views/tags/import.html.erb` resolves `t(".header")` to
  `tags.import.header`. Each top-level key in this file corresponds to
  one view directory under `app/views/` (core, non-namespaced views
  only - a namespaced module's own views use `en.<module>.views.yml`
  instead, e.g. `electrical/en/en.electrical.views.yml`).
  - This is **not** limited to views backed by a full CRUD model with
    index/new/edit/show. Any view directory gets a top-level key the
    same way - `roles:` (a one-off role-assignment flow, not a CRUD
    resource), `errors:` (the dedicated whole-page error views,
    `errors/forbidden`, `errors/conflict`, etc., rendered via
    `rescue_from` rather than a normal controller action), and
    `import:` (the shared `app/views/import/` wizard views) are all
    real examples already in this file, sitting alongside full CRUD
    resources like `tags:`/`documents:`.
  - A partial shared across several callers (e.g.
    `import/_upload_form.html.erb`) still resolves `t(".help")` against
    its own real path (`import.upload_form.help`), regardless of which
    controller/action renders it.
- **`en.yml`** holds everything else: translated via an explicit,
  fully-scoped `t("some.key")` call from a view, controller, model, service,
  or policy, where there's no single view path to shortcut against and
  it isn't an `activerecord:` model/attribute/validation key.
    - some examples:
      - flash messages
      - button labels
      - custom messages
  Content here is grouped by
  subject/feature (`pundit:`, `flash:`, `projects:`, `import:`, ...),
  not by view path.
- Quick test: if it's a model/attribute name, validation message,
  help message, or non-standard error message, it belongs in
  `en.models.yml` under `activerecord:` (or the top-level
  `attributes:` fallback for a shared label), whether you call it
  explicitly or let Rails resolve it implicitly. If it's only ever
  rendered by one specific view (or a partial with one clear virtual
  path) via `t(".foo")`, it belongs in `en.views.yml`. Everything else
  explicit and non-view belongs in `en.yml`.

### Translating Database Content

Most translation here is for Rails-generated/static UI text (the file
split above). A few database-backed catalog models also get their name
translated - but only while the row still shows a seeded/standard
default, never once it's customized:

- `Discipline#display_name` translates `xx.discipline.yml` (keyed by
  registry `code`) only while `name` still matches its registry entry's
  default; a renamed or project-defined discipline shows its own stored
  name as-is.
- `Workflow#display_name` translates `xx.workflow.yml` (keyed by `code`)
  only for the shared global catalog (`project_id` nil); a project's own
  clone (see `#clone_for`) always shows its literal stored name, even
  unedited.
- `ComplianceStrategy#display_name` translates `xx.compliance_strategy.yml`
  (keyed by `code`) whenever a key exists for that code - there's no
  project-owned tier to gate on, so a custom, non-catalog entry just
  falls back to its stored name.

The rule underneath all three: a **seeded catalog default** is
translated by matching a stable `code`, because every project with that
code means the same canonical thing. **Custom content a user actually
typed** - a renamed discipline, a project's own workflow clone, a
bespoke compliance strategy, free-text fields like
`Tag#service_description` - is never translated; it's displayed exactly
as stored, since translating it would mean guessing at, or silently
rewriting, what someone wrote in their own language.

A new catalog-style model following this pattern needs its own
`display_name` method (not the bare `name` attribute used directly in
views) and its own `xx.<model>.yml` keyed by whatever stable identifier
distinguishes "this is the standard one" from "this has been
customized."

### Translation Keys

- Use nested namespaces that match the application structure
- Keep keys in snake_case
- Group related translations under common namespaces

### Best Practices

- Keep translations close to where they're used
- Avoid duplication by using YAML references (`<<: *anchor_name`)
- Use descriptive keys that indicate where they're used
- Add comments for context when the meaning isn't obvious

### Maintenance

When updating translations:

1. Be sure to update all language versions.
1. Keep the .yml structure exactly consistent between language files.
1. Never alter keys without thorough retesting, it is not always obvious where translations are used.
1. Update this document if you introduce new organizational patterns.
