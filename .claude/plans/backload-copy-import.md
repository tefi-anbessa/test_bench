# Backload copy/import to existing models

## Context

Issue #16's copy facility (see `.claude/plans/copy-facility.md`, now fully
implemented) made single-copy, bulk-copy (`CopyableResource`), and
from-file import (`Importable`) available as generator-driven, opt-in
mechanisms - but only for *new* scaffold/tagable-generated models going
forward. No existing, already-live model has ever actually had any of
these three retrofitted onto it. Confirmed by direct audit: every
`import`/`copy` route in `config/routes.rb` today belongs only to the
generic Tagables/Tags mechanism (Part B); zero hand-written
`NestedResourcesController`-based controller includes `Importable` or
`CopyableResource`; zero hand-written show/index view has a Copy button.
The policy layer needs no work - `copy?`/`copy_from?`/`import?` are
already inherited for free by every `DisciplineResourcePolicy`/
`ProjectResourcePolicy` subclass, and none of the 3 candidate models'
policies override them.

This plan "backloads" the facility onto the 3 existing, hand-written,
catalog-style `NestedResourcesController` models that still lack it:
`Location`, `DocType`, `CableType`. `Document` stays explicitly deferred
(confirmed with the developer: it needs its own cross-project
`doc_type_id` re-resolution design, a separate follow-up, not
scope-creeped in here).

`ChangeManagement::Request`/`Order`/`Proposal` are explicitly **out of
scope, not just deferred** - confirmed with the developer that copy/
import doesn't make sense for change-management records at all, not even
single-copy. They are live workflow records (`current_stage_id`,
approval/stage progression) tied to one specific request/proposal/project
at a time, not catalog/reference data meant to be templated or bulk-
loaded. Their existing `after_build_hook` overrides (none of which call
`super`) are correct as they stand and should not be touched by this
work.

## Audit (per-model shape, already confirmed by reading schema/model/controller)

**Corrected mid-implementation (caught before writing any generator
code, not after - same "verify, don't trust the table" lesson as the
tagables mistake earlier in this session):** the original table below
claimed `Location` gets from-file import. That's wrong, and it's not a
generator gap - it's a real architecture boundary. `Location`'s policy
is `ProjectResourcePolicy`, which has **no `import?` method at all**
(confirmed: `grep -n "def import?" app/policies/project_resource_policy.rb`
returns nothing - only `DisciplineResourcePolicy` defines it). Every
piece of the import stack (`Importable`, `Import::Base`, the `import?`
class-level branch's own comment) assumes a row resolves to *some*
discipline, even for a "project-wide" import - "project-wide" there
means *spans several disciplines in one project*, never *no discipline
at all*. `Location` has no discipline association whatsoever by design
(`app/models/location.rb`'s own comment: "a location isn't scoped to
one discipline... every discipline in that project shares the same set
of locations"). Building import for a structurally-discipline-less
model would mean inventing a new authorization shape from scratch
(`ProjectResourcePolicy#import?` with no discipline involved at all) -
a real, separate design decision, not something to slip in as a side
effect of this backload. **`Location` drops from-file import from this
plan's scope entirely** - it keeps single-copy only (already free) plus
its view button (Part 4).

| Model | Nesting | Own FK columns | `after_build_hook` override? | Import? | Bulk-copy? | Single-copy blocker |
|---|---|---|---|---|---|---|
| `Location` | `:project` | `project_id` (nullable) | no | **No - see correction above** | No (bulk-copy picker is discipline-only, see below) | none - just add view button |
| `DocType` | `:discipline, :project` | `discipline_id` (nullable), `compliance_strategy_id` (global, not scoped - no resolution needed) | no | Yes, discipline-only - see correction below | Yes | none - **done, see Part 1** |
| `CableType` | `:discipline, :project` | `discipline_id` | yes, no `super` | Yes, discipline-only | Yes | needed a model-specific override - **done, see Part 1** |

Bulk-copy (`CopyableResource`) is only buildable for `:discipline`-primary
nesting - its candidate-list/picker logic only knows how to resolve a
source *discipline's* own project (confirmed in the original plan and
unchanged here). `Location` is `:project`-nested with no discipline
association at all, so bulk-copy is out of scope for it regardless -
no new project-level bulk-copy picker is being built here either, that
would be its own, separate, larger feature.

**Corrected again, before writing any Part 2 code - same lesson as
`Location` above:** the original table claimed `DocType`'s import would
cover "both `:project`/`:discipline` contexts," mirroring its dual
`NESTED_SCOPES`. That's wrong, checked against `ScaffoldGenerator`'s own
validation (`validate_import`): `--import` only ever accepts ONE fixed
`--nesting` value, `:project` OR `:discipline`, never both - there's no
dual-nesting import convention anywhere in the codebase to copy. And
`DocType`'s own dual nesting is only ever a dual *index*-viewing
convenience (`NESTED_SCOPES = [:discipline, :project]`, project entry
only for browsing every discipline's doc types on one page) - its
`new`/`create` actions are, and always have been, discipline-only
(`_form.html.erb`'s form always posts to `discipline_doc_types_path`,
never a project-nested path). Import belongs with `new`/`create`, not
with the dual-nesting index: **`DocType`'s import is discipline-nested
only**, exactly like `CableType`'s - no project-wide import route, no
project-wide import button (the project-wide index page's "New" button
is already conditioned on `@discipline.present?` for the same reason;
the import button follows the identical condition).

## Approach

### 1. Single-copy: `Location`/`DocType` already work, `CableType` needs its own override

**Status: done, all 3.**

- `Location`: no `after_build_hook` override existed, so single-copy
  already worked at the controller/policy layer - only the view button
  was missing (added, Part 3 below).
- `DocType`: **corrected mid-implementation, after writing the view
  button** - `DocType` turned out to already have its OWN bespoke
  copy-from mechanism (a `copy_from` template `<select>` baked into
  `_form.html.erb`'s new form, merged into `resource_params` at
  submit-time), predating this session's generic copy facility and not
  mentioned in the original audit. Raised to the developer as a genuine
  three-way choice (add the generic button alongside it / skip the
  generic button for `DocType` / replace the bespoke one) - developer
  chose to replace it. Removed the `copy_from` select
  (`_form.html.erb`), the template-merge logic and `@copy_from_selector`
  (`doc_types_controller.rb`'s `resource_params`/`setup_additional_form_data`),
  no test coverage existed for the removed behaviour so nothing else to
  update. `DocType` now uses the exact same generic mechanism as every
  other model here.
- `CableType#after_build_hook` (`app/controllers/cable_types_controller.rb`):
  needed its own override, not a bare `super` - `Copyable.attributes_for_copy`
  only copies `CableType`'s own columns, never the polymorphic `detail`
  subtype's attributes. **Found and fixed a real bug while writing this**:
  calling `super` *before* (re)building `resource.detail` let
  `attributes_for_copy` silently carry the delegated_type's own
  `detail_id`/`detail_type` backing columns across verbatim (they're
  ordinary `cable_types` columns, not excluded), repointing the new
  record at the SOURCE's own persisted detail row instead of a fresh
  one - confirmed via a failing test before the fix landed. Correct
  order: call `super` first, THEN (re)assign `resource.detail =
  detail_class.new`, THEN copy the source's own `detail.attributes`
  (minus id/timestamps - no FK of its own to exclude, `has_one
  :cable_type, as: :detail` carries no `cable_type_id` column) onto it,
  only once the source's own `detail.class` matches the destination's
  `detail_class` (left blank, not guessed at, when they differ - same
  principle `Copyable.find_catalog_match` already uses).
- `copyable_resource.rb`'s header comment updated to say `CableType` now
  calls `super` (no longer blocked), while still correctly naming
  `ChangeManagement::Order`/`Proposal` as blocked (still out of scope).
- New controller test coverage added to each model's own
  `*_controller_test.rb` (not a new file): prefill-from-same-scope,
  cannot-copy-from-another-project, and (`CableType` only) the
  detail-attributes-transfer and mismatched-module-leaves-blank-detail
  cases, using the existing `:instrument_cable_type` factory. All pass,
  plus full regression (existing controller/system/model tests for all
  3 models, `zeitwerk:check`) clean.

### 2. From-file import and bulk-copy: by hand, not via the retrofit generator

**Status: done, both models.**

**Corrected again, per explicit developer direction:** `lib/generators/project_assistant/import_generator.rb`
(the standalone retrofit generator, invoked as `bin/rails g
project_assistant:import ModelName`) is being deprecated, not extended.
`--import` lives only on `ScaffoldGenerator` now (driving both methods,
no separate `--copy` flag - that rename happened earlier this session),
and `TagableGenerator` bakes import+copy in unconditionally with no flag
at all - the standalone generator's own reason to exist is going away.
So: **do not add a `--copy` option to it, do not fix its
`authorize_import!` bug, do not run it, do not add
`test/generators/import_generator_test.rb`.** All of Part 2/3's
generator work from the previous version of this plan is dropped
entirely - leave `import_generator.rb` untouched.

Instead, for `DocType` and `CableType`, hand-write the same end state
the generator would have produced, copying the already-proven-correct
shape straight from `ScaffoldGenerator`'s own templates
(`lib/generators/project_assistant/scaffold/templates/controller.rb.erb`,
its routes-insertion logic, `model.rb.erb`'s `IMPORTABLE_ATTRIBUTES`
block) and from the real, working tagable implementation - not by
reading `import_generator.rb` for reference, since that code path is
going away:

- `app/controllers/doc_types_controller.rb` /
  `app/controllers/cable_types_controller.rb`: both `include Importable`
  AND `include CopyableResource` - now that `DocType`'s import is
  corrected to discipline-only (see above), there's no asymmetry left
  between the two models here; both get the same two concerns. Add
  `before_action`s to cover `import create_import copy create_copies`'s
  own `@discipline`/`@project`/`@swatch` needs. **Corrected again, caught
  empirically while implementing `CableType` (full regression run broke
  `index`/`new`/`create`/`edit`/`update` outright - not a hunch, an
  actual failing test) - Rails does NOT merge two `before_action`
  registrations of the same bare method symbol under different `:only`
  lists; the second one REPLACES the first wholesale** (confirmed via
  `CableTypesController._process_action_callbacks` - the original
  `set_parent`/`require_project!` entries were simply gone). The
  codebase already has the correct, working answer to this exact
  problem - `TagsController`'s own `set_parent_for_import`/
  `require_project_for_import!` distinctly-named wrapper methods (see
  its own comment on this), which avoid the collision by never reusing
  the bare symbol. Use that same pattern here: `set_parent_for_import_and_copy`/
  `require_project_for_import_and_copy!` wrapping `set_parent`/
  `require_project!`, registered under their own names, plus a bare
  `set_swatch` before_action (no existing registration under that name
  to collide with). Add `importer_key`/`authorize_import!`
  private methods - both models' import is discipline-only (never
  reachable with `@discipline` nil), so, unlike the generator's own
  shared template (which guards with `if @discipline.present?` to also
  cover a `:project`-nesting case neither model actually has),
  `authorize_import!` here can just be `authorize
  @discipline.<assoc>.build, :import?` unconditionally - simpler, and
  with no latent nil-discipline gap to get wrong.
- `config/routes.rb`: add `collection do get :import / post :import,
  action: :create_import / get :copy / post :copy, action:
  :create_copies end` to each model's existing discipline-nested route
  block only (never the project-nested one - matches `new`/`create`'s
  own existing routing, which is also discipline-only for both models).
- `app/models/doc_type.rb` / `app/models/cable_type.rb`: add
  `IMPORTABLE_ATTRIBUTES`, matching `model.rb.erb`'s own derivation
  (every attribute/association FK except primary key/timestamps, plus
  `discipline_id`).
- `app/services/import/doc_types.rb` / `.../cable_types.rb`: new
  importer classes, same shape as any scaffold-generated
  `Import::<Plural> < Import::Base`. `DocType`'s resolves
  `compliance_strategy_id` by `code` (a global, unscoped resource - not a
  catalog reference needing discipline resolution). Both skip the
  per-row "Discipline" mapped column entirely (unlike `Import::Tags`) -
  since import is discipline-only for both, `context[:discipline]` is
  always already known, never resolved from a sheet column.
  Enum-column coercers follow `Import::Electrical::Motors`'s own
  precedent exactly: normalize case/spacing only for fields whose real
  enum keys ARE lowercase_with_underscores (`primary_role`,
  `construction`, `fire_protection`, `storage_type`) - verified each
  one's actual key set first (`Constants.cable.*`/`Constants.doc_type.*`)
  rather than assuming; several of `CableType`'s own enums
  (`conductor_material` - "Cu"/"Al", `armour` - "SWA" etc.,
  `voltage_rating` - "600/1000V", `temperature_rating` - "75˚C") have
  fixed-case/symbol keys where downcasing would actively break matching,
  so those stay a plain stripped passthrough instead - documented inline
  per field, not glossed over.
  - **Found and fixed a real, structural gap in `Import::Base` itself**:
    `CableType#detail` is a presence-validated, polymorphic
    `delegated_type` association with no column of its own in
    `permitted_attributes` - `Import::Base#build_and_validate_record!`
    had no seam for building anything beyond a plain
    `model_class.new(attributes)`, so every `CableType` row would
    *always* fail validation. Added one new optional hook,
    `build_record(attributes)` (default: the same plain `.new` call),
    matching the shape of every other already-existing optional hook in
    that file (`post_process_attributes`, `after_commit_row`, etc.) -
    `Import::CableTypes` overrides it to build the discipline's own
    blank detail, exactly mirroring
    `CableTypesController#after_build_hook`'s own fix.
  - **Found and fixed the identical detail_id/detail_type leak bug in
    bulk-copy too**, never caught before because `CopyableResource` had
    never been included in a real controller until this session -
    `copy_selected_resources` builds `new_resource` directly from
    `Copyable.attributes_for_copy`, bypassing `after_build_hook`
    entirely, so it carried the exact same bug the single-copy path had
    before its own fix (confirmed empirically: a controller test's
    assertion passed for the wrong reason - the "new" detail was
    literally the SOURCE's own row, same id - until a `refute_equal` on
    the detail ids was added and the fix applied). Added
    `after_bulk_copy_build_hook(new_resource, source)` to
    `CopyableResource` (default: no-op, same "optional hook" shape),
    overridden in `CableTypesController` to rebuild/copy detail the same
    way `after_build_hook` does.
  - **Found and fixed one more pre-existing, never-exercised bug while
    wiring the view button**: `copyable_resource/_picker.html.erb` called
    `helpers.public_send(...)` - correct inside a *controller*, but
    `helpers` isn't defined that way inside a *view* (confirmed against
    `change_management/shared/_transitions.html.erb`'s own working
    bare-`public_send` convention). Dropped the `helpers.` prefix - a
    real fix benefiting any future `--copy` model, not just these two.
- CSV fixture + service/controller/system test files: same shape as
  `ScaffoldGenerator`'s own `import_service_test.rb.erb`/
  `import_controller_test.rb.erb`/`import_system_test.rb.erb` produce,
  adapted by hand. **Found one more latent bug in the (never-run)
  `import_controller_test.rb.erb` template itself while adapting it**:
  it has the generated test class `include ControllerTestHelper`, whose
  generic CRUD tests get pulled in too and fail outright, since that
  concern's own `#resource_class` derivation
  (`self.class.name.sub('ControllerTest', '')`) assumes the test class
  is named `"...ControllerTest"` - never true for this template's own
  naming (`<Model>ImportTest`). Worked around in the hand-written files
  by including `TestSetupHelpers` directly instead. **Correction**: this
  plan's own "don't touch anything generator-related" directive (Part 2
  above) only ever covered the deprecated standalone
  `import_generator.rb` - it does not cover `ScaffoldGenerator`'s own,
  actively-maintained templates. Conflating the two left this real bug
  unfixed in the template that every future `--import` scaffold run
  would still hit; caught and corrected in a later session - the
  template itself now `include TestSetupHelpers` directly (matching the
  hand-written fix and `import_system_test.rb.erb`'s own
  `SystemTestHelpers`-based precedent), with `scaffold_generator_test.rb`
  updated to match. **Status: done.**
- Locale files: `import:` sub-block under each model's `views:` section
  (`title`/`header` keys), matching `insert_translations`'s own shape.

(`Location` gets none of this - no import, no bulk-copy, per the
correction above - it keeps single-copy only.)

### 3. Views: add the Copy/Import buttons by hand

None of these 3 models' views are scaffold-generated (they predate the
scaffold generator's own `--import`/copy support), so the button markup
needs to be added by hand, matching the exact pattern the scaffold
template (`lib/generators/project_assistant/scaffold/templates/views/index.html.erb`
and `.../show.html.erb`) now generates:

- `DocType`/`CableType` index pages: `import_button(import_path:,
  copy_path:, record:)`, same helper this session's tagable-view fix
  used (Part B, above) - it degrades to a plain import-only button
  automatically if a future case ever has one method without the other,
  so it's safe to use even though both happen to apply to both models
  here. **Status: done, both.**
- `Location` index page: no button at all needed/added - it has neither
  import nor bulk-copy (see corrections above).
- All 3 models' show pages: `nav_button(action: :copy, ...)` - single
  copy applies to all three regardless of nesting shape. **Status:
  done, all 3** (`DocType`'s replaces its old bespoke `copy_from`
  select, see Part 1's correction above).

## Verification

**Status: done - plan fully implemented.** All of the below ran clean,
one file at a time per CLAUDE.md, alongside the full pre-existing
regression suite for all 3 models (model/controller/system tests) and
the generator suite (`scaffold_generator_test.rb`,
`tagable_generator_test.rb`) - confirming none of this session's shared-
code fixes (`Import::Base#build_record`, `CopyableResource#after_bulk_copy_build_hook`,
`nested_resources_controller.rb`'s `copy_from_source_resource` now
returning `source`, `_picker.html.erb`'s `helpers.` fix) regressed
anything already working.

1. `bin/rails test test/models/location_test.rb`,
   `test/models/doc_type_test.rb`, `test/models/cable_type_test.rb` -
   after the `after_build_hook` change. Done.
1. New controller test coverage per model for the single-copy path
   (`copy_from_id` pre-fills correctly, the structural FK comes from the
   current context not the source) - added to each model's own existing
   `*_controller_test.rb` rather than a new file. Done.
1. For CableType specifically: a test that single-copy's `detail`
   attributes transfer when source/destination `cable_type_detail_class`
   match, and leave a blank detail (not a crash) when they don't. Done.
1. For `DocType`/`CableType` (not `Location` - it gets neither method):
   new standalone `*_import_test.rb` controller test coverage for
   import/create_import AND copy/create_copies (`TestSetupHelpers`
   directly, not `ControllerTestHelper` - see Part 2's own note on why),
   `test/services/import/doc_types_test.rb` /
   `test/services/import/cable_types_test.rb`, and new
   `*_import_system_test.rb` system tests for the upload-to-commit
   import flow. Done.
1. `bin/rails zeitwerk:check` after all edits. Clean.

## Later correction: Location import added after all

**This supersedes the "Location drops from-file import from this plan's
scope entirely" correction above.** In a later session, as part of
backfilling import onto the remaining tagable models, the developer
asked for `Location`'s own missing piece to be fixed properly rather
than left out: `ProjectResourcePolicy#import?` was added (mirroring
`DisciplineResourcePolicy#import?`, scoped to `record.project ==
current_project` instead of a discipline), and `app/services/import/locations.rb`
was built the same shape as `Import::DocTypes` - plain `Import::Base`
subclass, no discipline column to map at all since `context[:project]`
is always already known. `Location::IMPORTABLE_ATTRIBUTES` includes
`project_id` (needed so `Import::Base#build_and_validate_record!`'s own
`permitted_attributes` slice doesn't drop it) - safe for single-copy
too, since `NestedResourcesController#copy_from_source_resource`
already excludes `"#{nesting}_id"` unconditionally via `exclude_fk`,
the same way `DocType#discipline_id` was already handled. `parent_id`
stays excluded (same reasoning as before - case-by-case judgement
needed, deferred to manual follow-up). Added the import button to
`locations/index.html.erb`, `locations/import.html.erb`, CSV fixture,
locale entries, and `locations_test.rb`/`locations_import_test.rb`/
`locations_import_system_test.rb` - all passing, `zeitwerk:check` clean.

This also surfaced and fixed a real security defect in
`ScaffoldGenerator`'s own `controller.rb.erb` template: its
`authorize_import!` was `authorize @discipline.<assoc>.build, :import?
if @discipline.present?` - for `--nesting=project` models `@discipline`
is always nil, so this silently no-op'd and **no Pundit check ran at
all** for a `:project`-nested model's import/create_import actions.
Fixed by switching to the already-generic `authorize new_resource_probe,
:import?` (defined in `NestedResourcesController`, always included),
which resolves correctly for both `:project` and `:discipline` nesting -
no template branching needed. `scaffold_generator_test.rb` updated with
an assertion covering the `:project`-nesting branch.
