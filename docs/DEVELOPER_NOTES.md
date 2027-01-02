# Developer Guidance

1. Read [Readme](../README.md), it is the primary documentation for installers and users. It explains the application's capabilities. [TODO: update readme]
1. Read [DOCUMENTATION_PREFERENCES](DOCUMENTATION_PREFERENCES.md), it explains the available documentation for the application and how to use it.
1. Read [KISS Principle](KISS_Principle.md), it is just a heads up on good design philosopy to follow. It was originally written to dissuade AI tools from over elaborating, however this seems to be an impossible mission.
1. Read this document. It explains the application objective, provides the details of the application structure, details the tools used to build and further develop the application, and references other documentation to further explain some sections.
1. The development backlog (development checklist, technical debt, refactoring opportunities, potential features) is tracked in the project's GitHub issues, not in this document. The pre-GitHub version of those lists is archived in [retired_check_lists](retired_check_lists.md) [retired_known_issues](retired_known_issues.md) for historical reference only.

## Application Objective

This application provides a unified approach to generating and maintaining the records associated with an engineer, procure, construct and operate project. The fundamental premise is to have a single source of information for all records available and readily accessed from anywhere it may logically be required, throughout the project lifecycle.

The application caters for various user scenarios, including:

- design and execute team such as a constructor, using a shared website app.
- engineering design service for multiple clients, using a shared website app.
- application installed in house for a single client.
- owner/operator of a facility, using either a shared website app or in house.

## AI Integration

This project has used more than one AI coding tool over time. AI can assist with repetitive tasks, can advise on coding conventions, can research the internet for use cases, and can assist with debugging. AI should not be relied upon when making fundamental design and architecture decisions.

The operational rules an AI must actually follow live in a file or files specific to the tool. This is a fast changing technology so the guidance should be checked before using.

### Developers Using AI

Let the AI tool consult whatever persistent memory it maintains rather than re-deriving project context from scratch each session.

#### Cascade

1. Cascade reads all contents in .windsurf/rules at the commencement of each session. Within rules, fundamentals.md directs it to read this document.

#### Claude

1. Claude Code reads [CLAUDE.md](../CLAUDE.md) automatically at the start of every session, which in turn points it at this document, `docs/DOCUMENTATION_PREFERENCES.md`, `docs/TESTING.md`, and `docs/ROLES_AND_PERMISSIONS.md`.

#### OpenAI Codex

1. Not used directly in windsurf to date. It has been used outside the app for internet reviews and general research.

## Documentation Maintenance

- These guidelines and requirements evolve over time.
- Any code changes should be reflected in the documentation.
- When modifying role permissions or access controls, ensure both [ROLES_AND_PERMISSIONS](ROLES_AND_PERMISSIONS.md) and the corresponding policy files are updated.

## Implementation

### Application Structure

The application has a core structure encompassing Users and the associated access control system, Projects, Disciplines, Tags and Documents. Engineering details are encapsulated in modules which correspond to engineering disciplines. Shared functionality requiring persisted data, such as data import and change management, are namespaced in functional modules. Modules are one level deep: a sub-discipline becomes its own top-level module, and the generators reject nested names.

#### Projects

Projects are the top level resource of this application. They "own" all the information resources needed to execute the project. Projects are "ring-fenced" for security, so users are almost always working on their current project. Refer to [ROLES_AND_PERMISSIONS](ROLES_AND_PERMISSIONS.md) for details on how the RBAC system implements this security model.

#### Disciplines and Modules

Disciplines are used to group engineering objects, and associate them to functional requirements. Each project has disciplines which can be selected from a core set including instrument, electrical, mechanical, etc. Core disciplines have associated modules, which provide the persisted data and code for discipline specific elements. Projects may add bespoke disciplines for grouping, but these will have no linked module for functionality.

Modules keep the app's file structure manageable. As well as engineering disciplines, they are used for namespacing and organization of shared functionality.

#### Tags

Engineering design elements require a tag to be assigned. Tags are used to label design elements, and link them to their own data, as well as to other elements, to documents, assets and other functionality. Tags belong to a discipline, which determines their available prefixes, via the prefix_schema attribute. Tags have a location reference, which records the physical location of the element, and includes information on the environment in which the element is located. Tags have an optional parent/child hierarchy.

#### Tagables

Tags can have a "tagable" model attached, which extends the information linked to the tag to include the specific information relevant to the type of element. For example, a motor and a cable have different information requirements, so the database needs to have a different table for each, but they share the structure of the tags table. Each of these models is known as a tagable model. All tagables are grouped into disciplines which associate them to the correct modules.

#### Documents and Issues

Documents are used to manage and control the issue of information on a project. The document model is located in the core application.

Each discipline has its own set of document types. A document must have a document type, which determines the discipline to which it belongs.

Documents can either be generated from the application database, or stored in a content delivery network from files uploaded by users.

Documents are provided with revision control for compliance with quality control standards. The issues model interfaces between the document model, the document type, and the workflow system. A document can have many issues. The document type assigns it to a compliance strategy, which is based on criticality. Each compliance strategy has a series of "milestones" or stages through which the document is expected to pass, until it is released for its ultimate purpose. Each milestone is assigned a workflow for checking and approval appropriate at that stage. Documents can be reissued, which starts the strategy over again. Refer to the workflow documentation for more details.

#### Change Management

The ChangeManagement module tracks and manages changes on a project.

The Request model records the instigation of change management processes. If a change request (CR) is considered beneficial, it is assigned to a lead discipline to develop a change proposal (CP). The CP fully evaluates the options, assess cost vs benefit, risk, and completes preliminary engineering design of the proposed change. After submission, the CP is reviewed and either approved, sent for revision, or rejected. If approved, a Change Order (CO) is raised and assigned to an implementation team.

A Change Order (CO) is like a document aggregating all the information related to the change. The CO carries its own narrative fields to describe the change and its implementation, but it can also reference any number of other documents, either modified or created to support the CO. A CO differs from an individual document, in that a CO is only provided with a single workflow through to release. After approval, it is locked from further modification. Any further change requires the change management system to be started from the CR again. "A change to a change is a new change."

#### Workflows

The workflows module provides a state machine for progressing document issues and the change management system.

A workflow is a graph of stages connected by transitions, not a simple linear sequence — a stage can offer more than one way forward (e.g. approve, reject, or send back for revision), and a transition can lead to any other stage, including back to an earlier one. Firing a transition moves the record to the transition's target stage and records the event in its transition history.

Workflows are shared catalog data, not owned by any one project, so the same standard workflow can govern the same kind of milestone across every project. A project may instead clone a standard workflow into its own private copy and customize that copy's stages and transitions freely, without affecting the shared original or any other project's clone.

Authorization to fire a transition is independent of the pundit policy create/edit permissions for the record it belongs to. Each stage names its own required role (and whether that role is scoped to the record's discipline or to its project), checked at the moment a transition is fired — a user may be unable to edit a record yet still be the one authorized to approve or reject it, or vice versa. See ROLES_AND_PERMISSIONS.md for the full permission rules.

Workflows are used two ways in the application: a Document's Issues each progress through one milestone's workflow, in sequence across the document's compliance strategy (see Documents and Issues above); a Change Request, Proposal, or Order instead progresses directly through a single workflow of its own, with no milestone sequence.

### Generators

The application includes rails generators to rapidly deploy extensions within the application structure explained above. Use the generators wherever possible, to ensure integrity of the code and consistency of user experience across the application.

1. A module generator sets up all folders and files for a new module, whether it is engineering discipline linked or not.
1. A scaffold generator completes all necessary work to add a new model in the application, including model, views, controller, and routes.
1. The tagable generator is a specialized version of the scaffold generator builds tagable models in an existing module.
1. The import generator is retained to add import facilities to existing models. (All new models have optional import facility from the scaffold generator, and non-optional import facility from the tagable generator.)

#### Import

Two paths are available for import of data to a project: from a spreadsheet or from another project (provided the user has access to both projects). Import of spreadsheet data (CSV, Excel `.xlsx`/`.xlsm`, OpenDocument `.ods`) is provided by a generic framework. Spreadsheet import is provided for all tagables, but is optional for other models- only add it to a model where bulk loading is a real user need. The module caters for CSV, Excel `.xlsx`/`.xlsm`, and OpenDocument `.ods`.

- `Import::Base` is the abstract superclass every importable model's plugin extends. It provides the shared wizard mechanics: spreadsheet reading (via `Import::SpreadsheetReader`, any supported format), column-mapping suggestion, dry-run row building/validation, and deferred/self-referential reference resolution (e.g. a Tag's own parent reference).
- `Import::Committer` performs the actual commit once a batch has been reviewed, inside a transaction. A generic `InvalidRowsError` rescue means an unexpected per-row save failure surfaces as a friendly re-render rather than a raw 500 - see Error Handling below.
- `Import::BatchesController` drives the shared wizard: upload -> (optional) worksheet selection -> column mapping -> dry-run review -> commit. A model's own controller only needs an entry point (`import`/`create_import` actions), added via the `Importable` concern.
- Two kinds of model can be imported:
  - **Discipline-resource models** (Tag, Document, DocType) import directly - each row becomes a new record.
  - **Tagable models** (Motor, Heater, etc.) import via `Import::TagableBase`, which never creates a Tag - it only *attaches* to an already-persisted, unassigned Tag by natural key (full_tag). Expected workflow: bulk-import the Tag register first (`Import::Tags`, with `tagable_type` set, left deliberately unassigned), then bulk-import the type-specific detail columns, which resolve and attach to those tags. Optional Tag-level columns (Service, Stage, Location, Tag Notes) can also be set in the same pass, without ever overwriting an existing value with a blank cell.
- New model support is added via the `project_assistant:import` generator (`--tagable` flag for tagable models), which scaffolds the importer service, view, locale entries, index-button injection, and starter tests - the same "generator first" convention as the scaffold and tagable generators.
- Bulk import is authorised the same way the single-record path already is (e.g. `TagPolicy#create?` for tagables) - it is not a separate authorization story.

### Internationalization

The application has been designed for international use from the outset. The layout header includes a locale setting with flag icon, and users are free to change to any of the supported locales using a drop down selector, at any time, on any page. Locale primarily affects language, but also time/date format, and currency. There is presently no connection to unit systems, and in some cases, metric units are hard coded.

- The intent is that all user facing text is provided with translations for all implemented languages.
- The application uses the rails-i18n gem to assist with internationalization. 
- This gem provides translations into many languages for the core rails features, including model validation, database errors, time and date functions, currency, etc.
  - For reference, a copy of the en version of those translations is saved in [config/locales/rails-i18n gem en for reference/en.yml.ref](../config/locales/rails-i18n%20gem%20en%20for%20reference/en.yml.ref). This file is not used in the application, it is simply a copy of the en.yml file that is provided by the rails-i18n gem. Check in this file if you are not sure whether a translation is already provided, and *avoid duplicating core translations* if possible. Also note that not all language files include all translations! It is a community work in progress...
- The locale setting follows the basic guidelines in [Rails Internationalization (I18n) API section 2.2](https://guides.rubyonrails.org/i18n.html#setting-the-locale-from-url-params).
- Changing locale is available in the layout header via a drop down menu.
- Region variants of a locale (e.g. `en-AU`) are supported via I18n's own fallback chain (`config.i18n.fallbacks = true`, set in every environment) rather than duplicating every translation file - a region only needs its own file for the handful of strings that actually differ; everything else falls back to the base language automatically. See "Adding a Region Variant" in [INTERNATIONALIZATION](../config/locales/INTERNATIONALIZATION.md).
- A locale's flag icon and display name are never hardcoded in Ruby - both come from `config/locales/core/supported.yml`, keyed by locale code (`flag:`/`language:`). Adding a locale/region never requires a code change.
- **Pitfall found the hard way**: when an interpolation argument in an `en.*.yml` string is renamed (e.g. `%{project}` → `%{scope_text}`), every other language's file using that same key has to be updated too, or it raises `I18n::MissingInterpolationArgument` the moment that key is rendered in that locale - Ruby/view code has no way to catch this at the call site, since the mismatch only exists inside the translation string itself. This has happened more than once (see git history around issue #17) - when renaming an interpolation argument, grep every locale file for the old name, not just `en`.
- The storage of translation files is detailed in the [INTERNATIONALIZATION](../config/locales/INTERNATIONALIZATION.md) document.
- In brief: a string rendered by one specific view via the implicit `t(".key")` shorthand belongs in `en.views.yml`, keyed by that view's own path - this applies to any view directory, not just ones backed by a full CRUD model (e.g. `roles:`, `errors:`, `import:` are all non-model view directories keyed this way). A string raised or set from non-view Ruby code (controller flash messages, service/model exceptions) with an explicit scope belongs in `en.yml` instead, grouped by subject rather than view path. See [INTERNATIONALIZATION](../config/locales/INTERNATIONALIZATION.md) for the full rule and worked examples.

### Constants

- Constants in Rails applications are the subject of debate in the forums. The understanding of what should be constant varies widely.
- The context for this application includes:
  - Engineering and scientific constants that are indepedent of the application, such as standard ratings for circuit breakers, cable sizes, etc.
  - Role Based Access Control (RBAC) system configuration.
  - Default setup for disciplines and associated prefix schemata.
  - Allowed values for enum type attributes.
- Refer to [CONSTANTS](CONSTANTS.md) for details on the constants management system implemented for this application.

### MVC Guidelines

Ruby on Rails implements the Model View Controller (MVC) pattern for data driven web applications.

#### Models

- In this application, models correspond to database tables. For example, there is a tags table holding the data for the class Tag.
- Every tagable type has its own model.
- Model classes include all logic pertaining to the object.
- Model classes include custom validations where required. Custom validations must include i18n translation of any custom error messages.
- All resource models have a `label` method: a human readable, non language specific identifier, unique within the record's immediate parent. It can be a reference to another attribute, or a combination of attributes. Use it wherever the parent is already obvious: buttons, navigation, card headers (`[context, label]`), selects limited to one parent, and flash messages.
- All resource models have a `long_label` method: `label` prefixed by the parent chain up to and including the project, joined with the project's `label_separator` (see `Project#chain_label`), e.g. `PRJ-E-PT0001`. Use it for view headers (show and edit), show badges, and selects that span more than one parent. A card whose record belongs to a parent the page doesn't show also uses it (e.g. a circuit or an issue).
  - The project itself has no parent, so its `long_label` is `code`, the same as its `label`.
  - A `doc_number` already contains the project and discipline codes, so `Document#long_label` is the `doc_number`, and `Issue#long_label` is the `doc_number` plus the revision.
  - A tag's `label` is shown in its project's presentation (separators and serial digits), and `full_tag` is the stored, fixed-width key used for uniqueness, sorting and matching. Don't show `full_tag` to users.

#### Controllers

CRUD operations refer to the four basic functions of persistent storage in computer programming: Create, Read, Update, and Delete. These operations are essential for managing data in databases and applications, allowing users to add, retrieve, modify, and remove data as needed. Rails controllers implement these operations as actions within the controller class. There are seven standard actions that are typically all implemented in a controller: #index, #show, #new, #create, #edit, #update, and #destroy. Create functionality is achieved using #new to present a form view to the user, and #create to process the form submission. Read functionality is achieved using #index to list all instances, and #show to display a single instance. Update functionality is achieved using #edit to present a form view to the user, and #update to process the form submission. Delete functionality is achieved using #destroy to remove an instance.

- Controller classes include logic for performing CRUD operations on the object.
  - Controllers are responsible for controlling access, by implementing the RBAC system.
  - Controllers are responsible for setting variables for the views, including select options that are derived from data.
  - Controllers are responsible for carrying out content modification actions.
  - Controllers are responsible for providing the user with feedback via an appropriate flash message after every operation that modifies content.

This application supports additional controller actions beyond the standard CRUD operations.

1. An import facility provides for import of data from a spreadsheet, or from another project.

   - The spreadsheet import controller actions are abstracted, implemented in the Importable concern, and individual controllers don't need any actions.
   - The import from other project (bulk copy) is implemented in the CopyableResource concern; unlike Importable, individual controllers still define their own `copy`/`create_copies` actions, which just delegate to it.

1. Copy facility allows copying an existing record to seed a new record with the same data.

#### Views

The scaffold and tagable generators build every view below from templates that already follow these rules, so a generated model needs no extra work. The rules matter when a view is written or changed by hand. Hand-written views should also keep the generators' anchor comments (e.g. `<!-- end project card body -->`), because the add_field and remove_field generators insert and remove fields there. See [GENERATORS](GENERATORS.md).

General rules for every view:

- Keep logic out of views. The controller sets the variables, Pundit policies control conditional buttons, and the presence of controller variables can control optional sections.
- Set a page title with `provide(:title, t('.title'))`. Titles and headers are translated in the module's `views.yml` (see [INTERNATIONALIZATION](../config/locales/INTERNATIONALIZATION.md)).
- Use bootstrap card styling with the swatch helpers (`container_styles`, `card_styles`, `card_header_styles`, `badge_styles`, `form_styles`).
- Use the helpers in [view_helper.rb](../app/helpers/view_helper.rb) and [navigation_helper.rb](../app/helpers/navigation_helper.rb) rather than writing markup by hand. They keep labels, translations, icons, buttons, and formatting consistent.
- Flash messages are set and translated in the controller, and the layout displays them. Bespoke explanatory messages go in `views.yml`.
- Set a view header on every view.

##### Index (`index.html.erb`)

- The header has three parts: a back link on the left, the header with its scope (`t('.header', scope_text: ...)`) in the middle, and new and import buttons on the right, each shown only when the policy allows it.
- A search form (`search_form_for`) contains:
  - text fields (`<attr>_cont`) for text attributes
  - `enum_search_select` for enums
  - `association_search_select` for associations with a short list of choices
  - `search_button(f)`, plus a clear button when a search is active
- The index table renders `_header` and then one `_row` per record.
- Pagy navigation goes in the card footer.

##### Header (`_header.html.erb`)

- Every `<th>` has `scope="col"`, or `scope="colgroup"` for a title header that spans columns.
- Use `sort_link(@q, :attr)` on sortable columns. Enums and discipline names sort by their translated labels automatically.
- The last column is the links column (`width="150px"`).

##### Row (`_row.html.erb`)

- Show each value with `index_attribute(row, :attr, type: ...)`. It formats the value for its type: an association becomes a link to the record, and text values are truncated with search matches highlighted. A blank value shows as a dash, except for associations and booleans.
- The last cell holds icon-only `nav_button`s for show, edit and delete, each shown only when the policy allows it.

##### Show (`show.html.erb`)

- The header has three parts:
  - left: the index button and the previous button
  - middle: a badge with the record's `long_label`, optionally followed by a title or service description (see the label rules under Models)
  - right: the next button, then edit, delete, new and copy, each shown only when the policy allows it
- A details card shows attributes using `show_attribute` helper.
- An associations card uses the `show_association` helper to display associated records as drop down cards.
- Also in the association card, if the record has_many children, an `_association/_children` partial is used to display the child records with links to their show pages.
- For a model with version history (all tagables, and models built with `--versions` option in the scaffold generator):
  - the edit, delete, new and copy buttons are hidden when viewing a past version, and a restore button is shown instead
  - the historical banner shows when viewing a past version
  - the `shared/versions` card goes at the end of the associations

##### New and Edit (`new.html.erb`, `edit.html.erb`)

- Only set `:title`, `:header` and `:button_text`, then render `_form`.
- The new header includes the scope where the record will be created, for example the discipline. The edit header includes the record's `long_label`.

##### Form

- Use `bootstrap_form_with` with the horizontal layout.
- Show the shared error messages at the top of the details card.
- Add a field with `form_field(f, :attr, type: ...)`.
- Use bootstrap buttons wherever possible for consistent appearance and behavior.
- Use bootstrap card format wherever applicable, for consistent appearance.
- Make use of the `show_association` helper for ancilliary information relevant to the form but not for modification. e.g. the ChangeManagement::Order form includes a collapsible card showing details of the Proposal that the order should fulfill.
- Selector fields should use bootstrap dropdowns for most cases, where the selection list is short and static. The form_field helper provides three options for selector fields: :select, :enum, and :enum_translated.
- Enhanced dropdowns (type-ahead search, remote/server-driven search, long option lists) should be used when the selection options are data driven and could be numerous. Use the form_field helper with :tom_select type. This invokes [Tom Select](https://tom-select.js.org/) and the generic Stimulus controller [tom_select_controller.js](../app/javascript/controllers/tom_select_controller.js). Read the controller's own header comment for the full `data-tom-select-*` attribute API.
  - Tom Select's own CSS is built for form controls (border, background, fixed sizing) - avoid using it outside a form context (e.g. a navbar) without expecting to override that styling.
- End with a footer holding Discard (confirmed, back to show or index) and Save (`yield(:button_text)`) buttons.

##### Card (`_card.html.erb`)

- A collapsible card that shows the record on another model's show page. The shared `_association` partial renders it, passing `object`, `context` and `id`.
- It has a link to the record, then its attributes using `show_attribute`.

##### Icons

- Bootstrap icons are used as graphical elements to support usability.
- The gem bootstrap-icons-helper simplifies finding the icons (notoriously difficult with the recommended installation methods).
- Icons have been copied to app/assets/icons.
- If a new icon is required, search in <https://icons.getbootstrap.com>, find the name and use it. (The website doesn't include sorting facilities so it is not easy to find by function unless the name corresponds to the function. AI can help.)
- The helper method bs_icon(name) in app/helpers/bootstrap_icon_helper.rb is used to further simplify icon usage.
- Bootstrap icon usage is now mostly encapsulated in the helper methods in [view_helper](../app/helpers/view_helper.rb) and [navigation_helper](../app/helpers/navigation_helper.rb). The following guidance is retained for use outside these helpers:

  - Typical usage, in a form footer's submit button:

    ```erb
    <%= f.button :submit, class: 'btn btn-primary' do %>
      <%= yield(:button_text) %>
      <%== bs_icon('save') %>
    <% end %>
    ```

  - Use `f.button`, not `f.submit`. `f.submit` renders an `<input>`, which can't hold content, so the icon would be dropped.
  - `<%==` outputs the icon's SVG without HTML escaping it.
  - Important: The double equals is used to prevent html escaping of the icon.
  - Be consistent in icon usage. Icons and colours used by the helpers are:
    - "list-columns-reverse" class "-info" for index views
    - "box-arrow-in-left" class "-secondary" for link to previous object same class
    - "box-arrow-in-right" class "-secondary" for link to next object same class
    - "box-arrow-in-down-right" class "-info" for link to child object
    - "box-arrow-in-up-left" class "-info" for link to parent object
    - "layers" class "-info" for link to project object
    - "collection" class "-info" for link to discipline object
    - "tag" class "-info" for link to tag object or index
    - "file" class "-info" for link to document object or index
    - "eye" class "-info" for link to view other objects
    - "link" class "-primary" for link to open a form for a new child object
    - "plus-square-fill" class "-primary" for new buttons to open a form
    - "file-earmark-arrow-up" class "-primary" for import buttons
    - "pencil-square" class "-warning" for edit buttons to open a form
    - "trash" class "-danger" for delete buttons to delete the object
    - "search" class "-primary" for search buttons on views
    - "x-square" class "-warning" for Discard Changes buttons on forms
    - "save" class "-primary" for save (create or update) buttons on forms
    - "files" class "-primary" for copy buttons, single or bulk (see CopyableResource)
    - "diagram-3-fill" class "-info" for children views
    - "arrow-counterclockwise" class "-success" for restore buttons
    - "arrow-right-circle-fill" class "-success" for advance/approve buttons on workflow transitions
    - "x-circle-fill" class "-warning" for reject buttons on workflow transitions
    - "x-circle" class "-secondary" for clear (search filter) buttons
- Flag icons are used to assist with locale/language selection.
  - The gem rails-icons is used with the library 'flags' to provide the icons.

### Error Handling

Errors are categorized as:

#### Unauthenticated access

- Users need to be authenticated by the devise system for all MVC actions.
- Errors are handled by the application controller rescue_from Devise::NotAuthenticatedError.
- Users are redirected to the sign in page.
- Controllers typically use a single before_action :authenticate_user! to implement devise security.
- Controller tests typically include one test to ensure that unauthenticated access is not possible.
- Tests can use the test helper method assert_unauthenticated.

#### Unauthorized access

- These are pundit authorisation failures.
- Generally, the workflow should not provide access to unauthorized functions.
- However, until the application is thoroughly tested in use, this is considered a lesser error than a security breach attempt.
- Errors are processed by the application controller rescue_from Pundit::NotAuthorizedError.
- Rescue includes a flash danger message with the translated standard error message, and redirects to custom error page /403 forbidden.
- Policy tests should be used to verify that policies meet their objectives, refer to [ROLES_AND_PERMISSIONS](ROLES_AND_PERMISSIONS.md).
- Controller tests should also include tests of unauthorized access, to ensure that appropriate authorization calls are included in relevant actions.
- Controller tests should only test the pass and fail paths, they are not intended to test the policy details.
- Tests can use the test helper method assert_forbidden.

#### User data entry errors

- These are errors that can be fixed by the user, such as missing required fields or invalid data.
- Required fields are highlighted by html5 without any additional code. Not sure how to translate these.
- Invalid data should be detected in the controller and the form displayed again with flash :alert messages.
- Rails manages standard model validation messages but check that the translations are provided in the core application (config/locales/rails-i18n gem en for reference/en.yml.ref).
- Model validation messages are displayed on form views using the partial app/views/shared/_error_messages.html.erb
- More complex validations of associations use custom error messages with their translations.
- Model tests should include test of each validation to ensure that user data entry errors are caught and translated error messages are added to the model object.

#### Bulk import row errors

- These arise during the spreadsheet-import wizard (see the Import section above) - a batch of rows, each independently valid or invalid.
- Per-row problems (missing required column, invalid enum value, reference not found, etc.) are shown in a review table before commit, with valid/invalid counts and an option to skip invalid rows and import the rest.
- `Import::Committer::InvalidRowsError` covers a different case: an unexpected failure *during* commit itself (e.g. a race condition - see `Import::TagableBase#after_commit_row`, which re-verifies a resolved Tag is still available immediately before linking it). This is rescued in `Import::BatchesController#commit` and rendered as a friendly re-render of the review step, not a raw 500.
- Tests should cover both: the per-row dry-run validation table, and a forced commit-time failure (e.g. a race condition) surfacing cleanly.

#### Security breach attempts

- These are trapped forbidden operations that should not be possible using normal workflows.
- They are probably injected HTML or JSON requests in an attempt to defeat the permissions system.
- Controllers need to be designed carefully to ensure all user provided data is sanitized. Frequent use of enum attributes, length validation, strong parameters, and explicit type checking can help prevent these attacks.
- When a controller detects invalid parameters, custom error class ConflictError should be raised, with a message key specific to the actual error.
- ConflictError is intentionally reserved for clear hacking/injection attempts only. Never raise it for anything a normal user workflow could trigger, including race conditions - those belong under "User data entry errors" above, or a dedicated rescue of their own.
- ConflictErrors are handled in ApplicationController by rescue_from ConflictError and method handle_conflict.
- handle_conflict is designed to log the error with the message code, render the custom /409 conflict page, and log out the current user, since a genuine hacking attempt warrants it. The logout step is currently deferred (not implemented): some existing ConflictError call sites can still be triggered by data races rather than a genuine attack, and logging a user out for a race condition would be worse than the problem it's meant to solve.
- TODO: audit existing ConflictError raise sites for any that a normal user (not an attacker) could trigger via a race condition or other non-malicious path, and fix or reclassify them. Only once that audit is clean should the logout step be reinstated.
- At present, the custom /409 page includes a flash alert with the translated error message. This may not be required in production if it is considered that 409 errors are definitely hacking attempts.
- Controller tests should include thorough test of each path through the controller to ensure that all security breach attempts are trapped.
- Tests can use the test helper method assert_conflict.

## Glossary

Resource: In rails, resource usually refers to an abstracted model. In this application, resource more often refers to an abstracted tagable model. Context should clarify which meaning is intended.
Record: Resource instance. Used very specifically internally in Pundit.
Register: This is Claude's name for the discipline list in Constants.
