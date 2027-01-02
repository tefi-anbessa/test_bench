# Spreadsheet export (GitHub issue #78)

## Context

Issue #78 extends export (#2, see `export-engine.md`) to files the user
downloads. This plan covers the `.xlsx` half only. PDF is a separate
issue, because it depends on production running Chromium with the Noto
fonts - a deployment decision, not a coding one.

What already exists:

* `Exportable#export_row` - each model's row as a hash of stable keys
  and raw values. 13 models include it; 10 are tagables served by
  `TagablesController`, plus `Location`, `Electrical::Demand` and
  `Electrical::Circuit`.
* `DataSnapshot.export_content(document)` (current content) and
  `DataSnapshot.content_as_of(event)` (content as issued) both return
  arrays of those rows.
* `Import::ColumnDefinition` - an importer's columns (key, English label,
  aliases, coercer). `#matches?` accepts the label, an alias, or the raw
  key as a sheet heading.
* `Importable` (controller concern), the `:importable` route concern, and
  `import?` in `DisciplineResourcePolicy`/`ProjectResourcePolicy` - the
  pattern export mirrors.

The aims, from the issue and its discussion:

1. Download a sheet of a model's records, with one sheet, or one sheet
   per value of a chosen group-by column.
1. Readable by people: translated headings and enum values.
1. Usable for transfer: an exported sheet can be edited and imported back.
1. The same sheet builder serves live data and Issue snapshots.

## Decisions

1. **Build from `export_row` hashes, not records.** Snapshots only have
   the hashes, so building from them is the one path that serves both.
   The live path calls `export_row` on the scope first.
1. **Don't change `export_row`.** Its keys and raw values are what
   snapshot diffs are stored against. Presentation (headings, enum
   translation) is a layer on top.
1. **Headings are translated** (`human_attribute_name(key)`), in the
   user's locale. Import round-trips only if the importer recognises
   them, so `ColumnDefinition#matches?` also accepts the model's
   `human_attribute_name` for the key in every available locale. This
   widens matching and doesn't change any existing match. Where an
   `export_row` key differs from the importer's key (e.g. `"tag"` vs
   `:full_tag`), the heading must still match the importer's column:
   check each model and note any mismatch for part 1.
1. **Enum values are translated** via `human_enum_name`, for keys in
   the model's `defined_enums`. Import must then accept a translated
   enum value - check the existing enum coercers (they normalise case
   and spacing only) and extend them to map translated values back to
   keys.
1. **The `id` column is left out.** Import matches on natural keys
   (e.g. the tag), not database ids, and ids mean nothing to other
   applications.
1. **Numbers stay raw** (no SI scaling or units in cells), so the sheet
   can calculate. Units, where a model has them, go in the heading.
1. **Generated during the request**, served with `send_data`. A
   background job with Active Storage only if large exports prove slow.
1. **`export?` is the same bar as `index?`.** Export is read-only and
   shows only what the index already shows.
1. **Sheet names** are cleaned and made unique: at most 31 characters,
   none of `[ ] : * ? / \`, not blank, unique ignoring case. A grouped
   sheet's full value is also a column on every row, so nothing is lost
   when a name is cut (row 1 must stay the headings, for import). Records
   with no value for the group-by column get their own sheet.
1. **File names** come from the project code, the model's plural name
   and the date, with anything not safe in a file name replaced. The
   project's label separator can be `:` or `/`, so labels can't be used
   as they are.

1. **A live export uses the index's current filter** (ransack `@q`),
   without pagination, and records what produced it. The record goes on
   a separate, last sheet, because import reads headings from row 1 of
   one sheet (the first by default), so nothing can sit above the
   table. It holds: project, discipline, model, the filter criteria
   (translated attribute and predicate names, and the values), group-by
   column, record count, user, date and time (user's time zone) and
   locale. A snapshot export records the document number, revision and
   transition instead of a filter. A filtered export's file name also
   says so, so two files can't be mistaken for each other by name.
1. **Orphans (tagables with no tag) are left out.** They're only
   visible to admins, not in normal users' scope, and have no tag to
   import against.

## Group-by decisions

1. **Associations, plus enums where useful.** Each model lists its keys
   in `export_group_by_keys`, next to `export_row`, so the menu stays
   short and the choice is per model. Every tagable offers `location`
   and the tag's `stage` (a number, 0 to 10, meant for grouping);
   those with a main type enum also offer it (e.g. `motor_type`,
   `heater_type`, `voltage_rating`, `measurement_type`).
1. **The value must be in `export_row`,** since snapshot exports only
   have the stored rows. The tagables' rows gained `"location"` and
   `"stage"`; every row shows as changed once in the next snapshot diff
   after that.
1. **A location groups by its `label` (name).** Names are unique within
   a project, and `Location#long_label` only adds the project's label.
   Other associations group on whichever value is unique in the project.
1. **Exact location**, not a higher level; a higher level would need that
   level's label in the row too.
1. **Sheet order:** numeric order for a numeric column (stage), name
   order otherwise.
1. **Rows with no value** get their own sheet, last, named from
   `exports.no_value`.
1. **Round trip:** import reads one sheet per batch, so a grouped export
   imports one sheet at a time. Teaching import to read every sheet is a
   separate change, left until it's needed.
1. **Import resolves the Location column** by name within the project
   (`Import::TagableBase`), so a location exported in a row imports back.

## Implementation plan

Each part is a separate commit with its own tests.

### 1. Flat export from the tagables index (done)

1. Add `caxlsx` to the Gemfile.
1. `Export::Spreadsheet` service: takes a model class, an array of
   `export_row` hashes and an optional group-by key; returns the
   `.xlsx` data. Headings, enum translation and sheet naming all live
   here, plus the last sheet recording
   what produced the export (the service takes that record as a
   separate argument, since live and snapshot exports record different
   things).
1. The index's ransack filter applied without pagination, orphans left
   out, and the filter criteria turned into translated text for the
   record sheet.
1. `ExportableResource` controller concern with an `export` action
   (named like `CopyableResource`, since the model concern already takes
   `Exportable`), and an `:exportable` route concern
   (`collection { get :export }`), mirroring `Importable` and
   `:importable`.
1. `export?` in `DisciplineResourcePolicy` and `ProjectResourcePolicy`.
1. Wire into `TagablesController` (covers the 10 tagable models) and add
   an export button on the index, next to import.
1. `ColumnDefinition#matches?` accepts translated headings; enum
   coercers accept translated values.
1. Translations for every new UI string, in every locale.
1. Tests: service (headings, enum values, sheet names including the
   31-character and forbidden-character cases, the record sheet),
   controller (download, filename, filter applied and recorded, orphans
   left out, policy), and a round trip: export a discipline's motors,
   import the file into another discipline, compare.

### 2. Group-by (done)

1. Per-model group-by keys, as settled in the group-by decisions,
   adding association labels to `export_row` where needed.
1. The Export button becomes a drop-down where a model has group-by
   keys: one sheet, or one sheet per value of each key. The group-by
   column is recorded on the summary sheet and in the file name.
1. Import resolves a Location column to the project's Location, and
   matches a translated Stage heading.
1. Tests: one sheet per value in name order (numeric for stage), a
   last sheet for blanks,
   enum groups named by label, an unoffered key refused, the button's
   menu, and the round trip carrying locations and stages through to
   commit.

### 3. Documents and Issue snapshots (done)

1. Export on a `:data_snapshot` document's show page:
   `DataSnapshot.export_content(document)`, the current content
   (`DocumentsController#export`). Not offered on a historical version.
1. Export on an Issue transition's snapshot page:
   `DataSnapshot.content_as_of(event)`, the controlled "as issued" copy
   (`IssuesController#export_snapshot`). The file name includes the
   document number, revision and transition, and the transition's date.
1. Group-by uses the content model's keys, as on the index.
1. The summary sheet records the document number and whether the content
   is current or as of a transition, plus the issue's revision.
1. Permissions: the document's `export?` (the same as `index?`).
1. Shared helpers (`ExportSupport`) for the group-by check, the
   summary's closing rows and the file name; `DocumentContentExport` for
   the two document-side actions.
1. Tests: a snapshot export matches the content as of that transition,
   not the current data; summary and file name; group-by; a file-storage
   document refused; a user with no role refused.

### 4. Rollout

#### 4a. Location, Demand and Circuit (done)

1. Each index gets the `:exportable` route and `ExportableResource`, with
   the export matching what the index shows: Location per project, Demand
   and Circuit project-wide (their indexes are), or one switchboard's
   circuits, which the summary and file name record (`export_context`).
1. Group-by keys: Location `parent`; Demand `basis`, `config`; Circuit
   `tag` (the switchboard, headed "Switchboard") and `phase`. Demand
   basis sheets are named by the enum key, since the labels exceed 31
   characters (`export_sheet_name_raw_keys`); the cells keep the label.
1. `DemandPolicy#export?` (= `index?`); the others inherit theirs.
1. Demand orphans are left out, as on the tagable exports.

#### 4b. Generators (done)

1. Scaffold `--export` (`--nesting=project` or `discipline` only):
   `Exportable` and `export_row` on the model (id, attributes except
   binary, associations by label), the associations other than
   polymorphic ones as group-by keys, an `export_scope` override for
   project nesting, `ExportableResource` and its hooks on the controller,
   the `:exportable` route, the index button, the `exportable.yml` entry
   and a starter export controller test.
1. Tagable generator, always: location and stage in `export_row`,
   `export_group_by_keys` of location and stage, associations by label,
   and the index's Export button.
1. A hash or array (jsonb) value is written to its cell as JSON.
1. Scaffold `--import` implies `--export` (import without export has no
   real case; export alone does, e.g. Demand and Circuit).
1. The tagable generator always creates import as well: importer
   service, import view, fixture and tests, `IMPORTABLE_ATTRIBUTES`, and
   `import_button` on the index. Sample import values use each field's
   `valid=` value or an enum's first key.
1. Index templates end their buttons with `<%# Index action buttons -
   generator insertion point %>`; `project_assistant:import` adds its
   `import_button` there, or prints a notice. The marker was added to the
   19 existing project-, discipline- and tagable-nested index views.
1. No `project_assistant:export` retrofit generator: the models left
   (4c) need their rows decided by hand, and the wiring is short.
1. `docs/GENERATORS.md` updated.

#### 4c. Tag, Document, DocType and CableType (done)

1. Each index, project- and discipline-nested, gets the `:exportable`
   route, `ExportableResource` and an Export button; each model is in
   `exportable.yml`, so can also be a document's content model.
1. Tag row: tag, discipline code, tagable type (class name), service,
   location, stage, parent (discipline-qualified), notes - the import's
   columns. Group-by: discipline, tagable type, location, stage, parent.
1. DocType row: code, discipline, name, description, storage type,
   compliance strategy (its code, which the import matches). Group-by:
   discipline, storage type, compliance strategy. Gated like the index
   (data controller, or project admin for the project-wide list).
1. CableType row: code, then the import's columns (enums as labels),
   including the jsonb columns as JSON text, which the import now reads
   back. Not the detail, which doesn't import. Group-by:
   primary role, construction. Export is gated like the index (custodian,
   or project admin for the project-wide list).
1. Document row: number, title, doc type, discipline, revision (latest
   issue's code), notes. Group-by: discipline, doc type. No importer.
1. Document content export renamed to `export_content`, so `export` is
   the index's.
1. Import::Tags now resolves its Location column by name (it was mapped,
   then dropped by `permitted_attributes`).

## Verification

* Each part's test files run one at a time.
* By hand: export motors in each locale, open in a spreadsheet program,
  check headings and enum values are translated; import an exported file
  back and see the dry run match without column mapping changes.

## Explicitly deferred

* PDF (separate issue).
* CSV and JSON exports for specific receiving systems, until one is
  named.
* Background-job exports.
