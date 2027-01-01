# Spreadsheet export (GitHub issue #78)

## Context

Issue #78 extends export (#2, see `export-engine.md`) to files the user
downloads. This plan covers the `.xlsx` half only. PDF is a separate
issue, because it depends on production running Chromium with the Noto
fonts - a deployment decision, not a coding one.

What already exists:

* `Exportable#export_row` - each model's row as a hash of stable keys
  and raw values. 13 models include it; 11 are tagables served by
  `TagablesController`, plus `Location` and `Electrical::Demand`.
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
   none of `[ ] : * ? / \`, not blank, unique ignoring case. The full
   group value goes in the sheet's first row. Records with no value for
   the group-by column get their own sheet.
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

## Open questions

1. **Group-by on associations, fields, or both.** See the discussion
   below; settle before part 2.
1. Ransack's predicate names ("contains", "equals") need translations in
   every locale; check what ransack ships and add the missing keys.

## Group-by discussion

Group-by is on associations (e.g. circuits by switchboard, tagables by
location, locations by parent), possibly also enum fields. Points to
settle:

1. **The value must be in `export_row`.** Snapshot exports only have the
   stored rows, so a grouping association's label has to be one of
   `export_row`'s keys. Some already are (`Electrical::Circuit`'s
   `"tag"` is its switchboard's label; `Location`'s `"parent"`); the
   tagables' location isn't. Adding a key to `export_row` is safe, but
   every row shows as changed in the next snapshot diff after it's added.
1. **`label` or `long_label`.** Grouping on `label` merges same-named
   records under different parents (two "Pump Room"s in different areas
   become one sheet). `long_label` is unique but longer, so it's more
   often cut to 31 characters for the sheet name (the full value is in
   the sheet's first row either way). Recommended: `long_label`.
1. **Hierarchies.** Locations nest. Grouping by the exact location is
   simplest; grouping by a higher level (e.g. area) would need that
   level's label in the row too.
1. **Enum fields.** Once the value is in the row, grouping on an enum
   (e.g. motor type) is the same mechanism, so allowing it costs
   nothing technically. The question is only whether it's useful enough
   to offer.
1. **Round trip.** Import reads one sheet per batch, so a grouped export
   imports one sheet at a time, unless import learns to read every
   sheet. Each sheet has the same columns, so reading all of them is a
   small change, but it's a separate one.
1. **Declaring it.** Each model lists its group-by keys in a class
   method next to `export_row`, so the choice is per model and the menu
   stays short.

## Implementation plan

Each part is a separate commit with its own tests.

### 1. Flat export from the tagables index

1. Add `caxlsx` to the Gemfile.
1. `Export::Spreadsheet` service: takes a model class, an array of
   `export_row` hashes and an optional group-by key; returns the
   `.xlsx` data. Headings, enum translation, sheet naming and the
   first-row group value all live here, plus the last sheet recording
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
1. Wire into `TagablesController` (covers the 11 tagable models) and add
   an export button on the index, next to import.
1. `ColumnDefinition#matches?` accepts translated headings; enum
   coercers accept translated values.
1. Translations for every new UI string, in every locale.
1. Tests: service (headings, enum values, sheet names including the
   31-character and forbidden-character cases, the record sheet),
   controller (download, filename, filter applied and recorded, orphans
   left out, policy), and a round trip: export a discipline's motors,
   import the file into another discipline, compare.

### 2. Group-by

1. Per-model group-by keys, as settled in the group-by discussion,
   adding association labels to `export_row` where needed.
1. The export button offers group-by as an optional choice; no choice
   gives one sheet.
1. Tests: one sheet per value, a sheet for blanks, duplicate names after
   cleaning made unique.

### 3. Documents and Issue snapshots

1. Export on a `:data_snapshot` document's show page:
   `DataSnapshot.export_content(document)`.
1. Export on an Issue's transition history:
   `DataSnapshot.content_as_of(event)`, the controlled "as issued" copy.
   The file name includes the document number and revision.
1. Permissions: the document's and Issue's own show bar.
1. Tests: a snapshot export matches the content as of that transition,
   not the current data.

### 4. Rollout

1. `Location` and `Electrical::Demand` (their own controllers).
1. The models queued for `Exportable` but not there yet: Tag, Document,
   Electrical::Circuit, CableType (each needs `export_row` first).
1. Generators: an `--export` option on the scaffold and tagable
   generators, alongside `--import`, wiring the concern, route and
   button. Update `docs/GENERATORS.md`.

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
