# Copy facility (issue #16)

## Context

Issue #16: "Provide facility to copy items to populate new forms. Provide
bulk copy from other projects." The RBAC spec (added via issue #38, in
anticipation of this issue) already commits to the shape of the
authorization: `docs/ROLES_AND_PERMISSIONS.md` says most resource
controllers get a `#copy` action alongside the existing `#import` one,
needing "a content modification role in the current project, where the
object will be created, and a show role in the source object, which may
be in another project where the user has a role." Issue #16's own comment
flags that today the only thing resembling this is an informal side
effect (admins can view any project by switching `current_project`, since
`user_has_project_role?` treats them as having a role everywhere) - never
a real `#copy` action or policy method.

Design discussion settled two distinct sub-features:

1. **Single copy** - a "Copy" button on a record's own show page, landing
   on the `new` form pre-populated from that record's attributes. Always
   same-project (you're looking at the record because `show?` already
   passed), so needs no new cross-project authorization - only the
   existing `new?`/`create?` bar applies on the destination side.
1. **Bulk copy from another project** - mirrors the existing
   spreadsheet-Import wizard's *shape* (pick a source → filtered/
   searchable list with checkboxes → commit) but not its machinery -
   Import's column-mapping/dry-run/background-batch infrastructure exists
   to handle an arbitrary uploaded file's unknown headers; a copy's
   source is already a structured record of the exact same model as the
   destination, so there's no mapping step to run at all. This needs new
   authorization: a `copy_from?` permission allowing show-level access to
   a record in a project other than `current_project`. (Later reframed,
   for scaffold models, as the second of two *import* methods rather
   than a separate user-facing feature - see "UI - Import entry point"
   below; the mechanism itself is unchanged.)

Decided per-model/field edge cases (confirmed in discussion, not
guesswork): auto-generated fields (e.g. `Document#serial`/`#doc_number`)
need no special handling - they're recomputed unconditionally in a
`before_create`-style callback (`Document#set_document_number`)
regardless of what a copy pre-fills, so copying them along is harmless.
Unique fields also need no special handling - the user decided to rely on
the normal validation error on submit rather than build a blank-out/
warning mechanism, since there won't be many of them. So the generalized
"what to copy" rule is simply: every attribute except the primary key,
timestamps, and whichever foreign key represents the record's own
*structural containment* (`discipline_id`/`project_id`, when the column
is literally present) - that one must come from the destination context,
never the source, or the copy would silently re-link itself to the wrong
project.

Scope, per explicit direction: build this generically (any
`DisciplineResourcePolicy`/`ProjectResourcePolicy`-based nested resource),
review but likely skip system resources (no project to copy from), make
tagables (`TagablesController`/`TagPolicy`) get both single and bulk copy
automatically/unconditionally (they need no per-model generator step at
all, unlike Import, since there's no column-mapping layer to generate).

For scaffold-generated resources, this was later revised (see Part C1):
single copy is **also unconditional** - every scaffolded model gets it
automatically, just like tagables, with no generator flag and no
per-model opt-in step at all. Bulk copy is reframed as the second of two
*import* methods rather than a separate feature - from the user's
perspective there's just "Import," which can bring records in from an
uploaded file or from another project. It therefore rides the existing
`--import` scaffold flag (Part C3) rather than getting a flag of its
own - enabling import enables both methods together, with no way to
turn on one without the other. A separate retrofit generator for the
from-project import method, mirroring how `project_assistant:import`
already retrofits the from-file method onto an existing model, was
considered and **deliberately skipped** (Part C4) - grep evidence showed
`ImportGenerator`'s own retrofit path has never actually been used on a
real scaffold-generated model (`include Importable` appears only on the
tagable controllers), so a dedicated retrofit generator for the
from-project method would be premature abstraction for what is likely a
true one-off; if a model ever needs it added after the fact, do it by
hand instead.

## System resources - reviewed, no new work

`Workflow` already has the equivalent capability via `#clone_to_project`
(`app/policies/workflow_policy.rb`, `app/controllers/workflows_controller.rb`) -
no change needed. `ComplianceStrategy`/`Swatch`/`SourceFormat`/`Role`/
`User`/`Project` have no project-scoped "copy from elsewhere" need (they're
either global/unscoped already, or (`Project`) don't have another project
to copy *from*). Nothing to build here - noted so this was a considered
decision, not an oversight.

## Document - known special case, not fully covered by the generic path

`Document` has no direct discipline/project column (`doc_type_id` only,
indirect via `doc_type.discipline.project`) and already can't use the
generic `NestedResourcesController#new_resource`/`#create_resource` for
this reason (see its own `new`/`create` overrides and their comments).
Blindly copying `doc_type_id` across projects would silently point a new
document at a foreign project's doc_type. Document is explicitly left out
of the generic opt-in path for now - if/when it gets copy support, it
needs its own per-model override (reset/re-resolve `doc_type_id` against
the destination project), the same way its `new`/`create` already deviate
from the generic mechanism. Flagged in the plan rather than silently
assumed to work. This exclusion now also covers single copy (Part C1),
since that too runs through `NestedResourcesController#new_resource`.
When Document's override is eventually built, it can reuse the generic
catalog-reference matcher from Part A3 below rather than inventing its
own - `DocType` has the same shape (per-discipline catalog, no portable
natural key) as `CableType`.

## Part A - Shared primitives

### A1. Policy predicates

Add two predicates to `DisciplineResourcePolicy` and `ProjectResourcePolicy`
(`app/policies/discipline_resource_policy.rb`,
`app/policies/project_resource_policy.rb`) - inherited automatically by
every subclass, `TagPolicy` included, the same way `import?` already is:

- `copy?` - **destination-side** check: can the user create a copy of
  this type in `current_project` right now. Identical shape to the
  existing `import?` (record-instance branch: `user_is_accredited?(record)
  && record.project == current_project`; class branch: any discipline in
  `current_project` where accredited). Extract the shared two-branch body
  from `import?` into a new private method (e.g. `accredited_for_current_project?`)
  that both `import?` and `copy?` call, rather than duplicating it.
- `copy_from?` - **source-side** check, new behavior: `user_has_project_role?(record.project)`
  with no `current_project` equality constraint at all - the one
  deliberate exception to every other policy method's project ring-fence,
  since crossing that boundary is this action's whole purpose. Record must
  be an `ApplicationRecord` instance (a specific source record/tag), never
  a class.

For tagables, both checks run against the **Tag** (same convention as
`import?`/`show?`/every other tagable action - never the tagable record
itself).

### A2. `copyable_attributes` helper

A small, pure helper (new file `app/models/concerns/copyable.rb` or a
plain module method on `ApplicationRecord` - recommend
`app/models/concerns/copyable_source.rb`, included nowhere, called
directly as `Copyable.attributes_for_copy(source, exclude_fk: nil)`):

```ruby
module Copyable
  def self.attributes_for_copy(source, exclude_fk: nil)
    excluded = %w[id created_at updated_at] + [exclude_fk].compact.map(&:to_s)
    source.attributes.except(*excluded)
  end
end
```

`exclude_fk` is the one structural FK to strip, resolved by the caller
from the destination resource's own nesting (`"discipline_id"` or
`"project_id"`, whichever column is actually present on
`resource_class`, if any - tagables and Document pass `nil`, they have
no such literal column).

### A3. Catalog-reference resolution (generic default)

A real gap surfaced after the rest of this plan was already settled:
`attributes_for_copy` strips only the *structural containment* FK, but a
copyable record can also hold a **catalog-reference** FK - a `belongs_to`
to a different, *also* discipline-scoped model (e.g. `Cable#cable_type`,
`Document#doc_type`) that is neither structural containment nor safe to
carry across verbatim. The source id is a real primary key, but it names
a row in the *source* discipline's own catalog - meaningless, or
actively wrong, once the destination discipline differs (every
cross-project bulk copy of a `Cable` would otherwise fail outright on
`Cable#cable_type_matches_discipline`'s validation, since the raw copied
id resolves to a `CableType` belonging to the wrong discipline).

Decided approach, per explicit direction: build one **generic default**
into the shared `Copyable` machinery, detected by reflection rather than
requiring every model to declare its own catalog FKs by hand - any
`belongs_to` on the copyable record (other than the structural
containment one, and other than a polymorphic association - see the
`from`/`to` note below) whose *target* class itself has a `discipline_id`
column is treated as a catalog reference needing resolution, not a
plain attribute to copy. Models with real special requirements (a target
class with no portable natural key at all, like a specific tagable
instance rather than a catalog entry) opt out and get a hand-built
override instead - the same escape hatch `Document` and (outside this
plan's scope entirely, already excluded by having no direct
discipline/project column and its own bespoke controller)
`Electrical::Circuit#switchboard` already represent. Expected to be
rare; revisit with something more deliberately multi-dimensional only
if real usage shows otherwise.

```ruby
module Copyable
  # ...attributes_for_copy as above...

  def self.catalog_references_for(klass)
    klass.reflect_on_all_associations(:belongs_to).reject(&:polymorphic?).select do |assoc|
      assoc.klass.column_names.include?("discipline_id") && assoc.foreign_key != "discipline_id"
    end
  end

  # Matches a source catalog record against its equivalent in the
  # destination discipline by comparing every attribute except
  # id/timestamps/discipline_id and whatever the class's own
  # `copy_match_excluded_attributes` adds - returns nil (no equivalent
  # yet) rather than guessing or creating one.
  def self.find_catalog_match(source_record, destination_discipline)
    klass = source_record.class
    excluded = %w[id created_at updated_at discipline_id] +
      (klass.respond_to?(:copy_match_excluded_attributes) ? klass.copy_match_excluded_attributes.map(&:to_s) : [])
    klass.where(discipline: destination_discipline).find_by(source_record.attributes.except(*excluded))
  end

  # { foreign_key => matched_id_or_nil }, one entry per catalog reference
  # on source's class. A nil here is deliberate, not a bug - see below.
  def self.resolve_catalog_references(source, destination_discipline)
    catalog_references_for(source.class).each_with_object({}) do |assoc, resolved|
      referenced = source.public_send(assoc.name)
      resolved[assoc.foreign_key] = referenced && find_catalog_match(referenced, destination_discipline)&.id
    end
  end
end
```

The caller (B1/B2/C1/C2's attribute-building step) merges
`resolve_catalog_references`'s result into whatever `attributes_for_copy`
produced, **overwriting** the blindly-copied source id. When no
equivalent exists yet in the destination, this deliberately leaves the
attribute `nil` rather than erroring explicitly - a required catalog FK
then fails the model's own ordinary presence validation on save, which
is exactly the same "let validation speak for itself" decision this plan
already made for unique-field collisions. For single copy this means
the `new` form simply renders with that field unset (the user picks one
manually, which is correct - the system genuinely doesn't know the
destination equivalent); for bulk copy it means that one row fails and
is counted in the existing failure count (Part B2) without aborting the
rest of the batch - no new error-handling path needed either way.

`CableType` needs the one concrete hand-tweak this mechanism calls for -
`#code` and `#spec_summary` are generated per-discipline sequence/derived
values (see `CableType#generate_code`), not real spec identity, so a
coincidental match on them would be meaningless and an honest mismatch
would wrongly block an otherwise-identical type:

```ruby
# cable_type.rb
def self.copy_match_excluded_attributes
  %w[code spec_summary]
end
```

Deliberately **not** addressed here: `Cable#from`/`#to` are polymorphic
associations to another tagable instance (e.g. a specific
`Electrical::Demand`), not a catalog entry - there's no sensible
"equivalent in the destination" to resolve by spec-matching at all. They
stay out of `catalog_references_for` (polymorphic associations are
excluded above) and simply get carried across as whatever
`attributes_for_copy` already does with them today, which - since
`from`/`to` are `optional: true` - means a cross-project copy ends up
with a dangling/mismatched reference rather than a load validation
failure. Flagged as a known, separate, deferred gap rather than silently
assumed solved by this mechanism.

### A4. Extract shared generator-injection helpers

`lib/generators/project_assistant/import_generator.rb` has several
private methods with no actual import-specific logic -
`rewrite_routes_section`, `routes_section`, `extend_before_action`,
`pad_lines`, `abort_with`. The scaffold generator's `--import`-gated
from-project templates (Part C3) need the exact same regex-injection
machinery for their own conditional blocks. Extract these into a new
`lib/generators/project_assistant/shared/generator_injection_helper.rb`
module, included by `ImportGenerator` (and by the scaffold generator
where it needs the same injection style), rather than duplicating ~150
lines. `ImportGenerator` itself is refactored to use the extracted
module (behavior-preserving - verified by re-running its own existing
generator test afterward).

This extraction also now has to cover the two-item Import dropdown
injection described under "UI - Import entry point" below:
`ImportGenerator#inject_index_view_button`'s regex needs to render the
dropdown whenever the from-project method (Part C2) is also present,
rather than inserting a plain single-item button.

## UI - Import entry point (two methods: file or project)

Per later direction, this isn't "Import and Copy sharing a UI slot" -
it's one feature, Import, with two methods, and the option flag is
`--import`, not a separate `--copy`/`--bulk-copy` flag (see Part C3).
Internally the two methods stay functionally distinct (separate
controllers/actions/routes/policies for the from-file wizard vs. the
from-project picker - nothing above changes), but on the index page
there's a single "Import" entry point, never a "Copy" button of its
own. Single copy (the show-page button that pre-fills `new` from one
record, Part C1) is unrelated to this and keeps its own separate
button - this is about the index-page import entry point only.

Chosen mechanism: the existing "Import" button (`ACTION_CONFIG[:import]`,
`app/helpers/navigation_helper.rb`) becomes a Bootstrap dropdown button
(`btn btn-outline-primary dropdown-toggle`, `data-bs-toggle="dropdown"`)
in the same slot it occupies today, opening a `dropdown-menu` with up to
two `dropdown-item` links - "From file" → the existing `import_path`,
"From project" → the new `copy_path` (the route/action/concern names
stay `copy`/`create_copies`/`Copyable` internally, per the
"functionally distinct in code" rule - only the user-facing label
changes, so the whole thing reads as Import). This follows the app's own
existing dropdown precedent (`app/views/layouts/_header.html.erb`'s
admin/project/user-menu dropdowns already use the same
`dropdown-toggle`/`dropdown-menu` pair), rather than introducing a new
interaction pattern.

Considered and rejected: a radio-button chooser form, the other pattern
already in this app (`app/views/projects/select.html.erb`, which uses
`f.radio_button` inside a `bootstrap_form_tag` to let the user pick a
project to switch to). Rejected because that pattern exists to collect
and submit a value; here there's nothing to submit - the choice *is* the
navigation, to one of two already-existing GET pages (the from-file
wizard's start page, or the new from-project picker). A radio form would add
a submit step and an intermediate page for no benefit over linking
directly from a menu item.

Button visibility is conditional per-model on whether Import is enabled
at all (mirrors `import?`'s existing `policy?` gate - there's no
separate gate for the from-project method, since it rides the same
flag):

- Import enabled (always true for tagables; true for a scaffold model
  generated/retrofitted with `--import`): render the dropdown with both
  items, "From file" and "From project."
- Import not enabled: no button, as today.

Because both methods now ride the same flag, there's no "only one
method available" case for a flagged-in model - enabling import enables
both ways to do it. (If a model's from-project method genuinely can't
work - e.g. Document's structural exclusion - that needs a one-off
override that drops just that menu item, not a second flag.)

This conditional lives in a new small helper, `import_button` in
`app/helpers/navigation_helper.rb` (built, and this part genuinely is
done - it gracefully degrades to a plain single button when only one of
`import_path:`/`copy_path:` is given, so it's safe to use even for a
model that only ever gets one method). It's meant to be used by: the
tagable generator template `index.html.erb` (B3), every real tagable
view already listing a New/Import button pair at the index header, the
scaffold generator's `index.html.erb` template (C3), and
`import_generator.rb`'s own `inject_index_view_button` injection point
(A4).

**Status: done, all 9.** Caught mid-session that a prior "tagables are
fully covered" claim was false - based on a grep that matched
`nav_button(action: :copy_tagable, ...)` as a false positive for `:copy`,
never actually checking which views called `import_button` versus the
old separate buttons. At that point only `electrical/motors/index.html.erb`
had it (the first/example conversion); the other 8 real tagable index
views (`cables`, `electrical/heaters`, `electrical/light_ccts`,
`electrical/socket_ccts`, `electrical/switchboards`,
`instrument/pressure_gauges`, `instrument/pressure_transmitters`,
`instrument/temperature_gauges`) still called
`nav_button(action: :copy_tagable, ...)` directly, with no import button
at all. All 8 have now been converted to `import_button(import_path:,
copy_path:, record:)`, matching Motor's own call exactly. One real bug
surfaced and fixed along the way: `cables_system_test.rb`'s own
hand-written override of `test_accredited_user_can_bulk_copy_from_another_project`
clicked the "From project" link directly via `find("a[href='...']").click`,
which breaks once that link moves inside a collapsed Bootstrap dropdown -
fixed to use the shared `click_tagable_link` helper instead (same one
the shared `TagableSystemTests` module already used). All 9 models'
controller + system tests re-run individually and pass.

`app/views/tags/index.html.erb` (the generic, cross-type tag listing)
deliberately stays on the old plain `nav_button(action: :import, ...)` -
`TagsController` never includes `CopyableResource`, there's no
`copy_path` for it to pair with, so `import_button` would render
byte-for-byte the same plain button. Not a gap, just confirmed rather
than assumed.

## Part B - Tagables (automatic, both single + bulk)

### B1. Single copy

`TagablesController#new` (`app/controllers/tagables_controller.rb`)
gains an optional `copy_from_tag_id` param, handled right after
`set_variables_from_params`/`@tagable = @tag.build_tagable`:

```ruby
if params[:copy_from_tag_id].present?
  source_tag = policy_scope(Tag).find_by(id: params[:copy_from_tag_id]) ||
    Tag.find_by(id: params[:copy_from_tag_id])
  raise ApplicationController::ConflictError, :out_of_scope if source_tag.nil? || source_tag.tagable.nil?
  authorize source_tag, :copy_from?
  @tagable.assign_attributes(Copyable.attributes_for_copy(source_tag.tagable))
  @tagable.assign_attributes(Copyable.resolve_catalog_references(source_tag.tagable, @discipline))
end
```

(`policy_scope(Tag)` alone won't find a cross-project tag - falls back to
a plain `Tag.find_by` since `copy_from?` itself re-validates access; this
mirrors how `import?`'s class-branch already reasons about access outside
the normal scope. The second `assign_attributes` call overwrites any
catalog-reference FK `attributes_for_copy` copied verbatim - e.g. Cable's
`cable_type_id` - with its resolved equivalent in `@discipline`, or
`nil` if none exists yet; see Part A3.)

No new route needed - reuses the existing `resource :tagable, only:
[:new, :create]` route (routes.rb:163), just with an extra query param.

### B2. Bulk copy

New collection routes alongside the existing `import`/`create_import`
pair (routes.rb:166-171, same `resources :tagables, only: [:index]`
block):

```ruby
collection do
  get :import
  post :import, action: :create_import
  get :copy
  post :copy, action: :create_copies
end
```

New actions on `TagablesController`:

- `GET copy` - branches on whether `params[:source_discipline_id]` is
  present (mirrors `Import::BatchesController#show`'s own
  branch-on-state style, just via params instead of a persisted status):
  - Absent: render a small picker form - source project (via
    `policy_scope(Project).where.not(id: @discipline.project_id)`) and,
    once a project is chosen, its disciplines.
  - Present: authorize the chosen source discipline's tags via
    `copy_from?` (checked once, coarse-grained, same spirit as `index?`'s
    own per-group computation rather than literally once per row) and
    render the existing tagable index listing/partial, scoped to the
    *source* discipline/type instead of `@discipline`, with a checkbox
    added per row (new, small `_copy_row.html.erb` reusing the normal
    `_row.html.erb` fields plus a leading checkbox cell - or add the
    checkbox conditionally to the existing `_row.html.erb` via a
    `copy_mode:` local, whichever reads cleaner once in the view).
- `POST create_copies` - given selected tagable ids + the source
  discipline/type (resubmitted as hidden fields, no persisted batch
  needed - this is a single request/response cycle, not an async job):
  for each selected id, re-fetch its Tag, re-`authorize ..., :copy_from?`
  (defends against a tampered id list), build a **fresh** Tag on
  `@discipline` (never carries over the source tag's own prefix/suffix/
  location/notes - those are destination-specific, same reasoning as
  single-copy never touching `tag_params`), build its tagable via
  `Copyable.attributes_for_copy` **and** `Copyable.resolve_catalog_references`
  (Part A3 - the latter overwrites any catalog FK, e.g. Cable's
  `cable_type_id`, with its resolved equivalent in `@discipline`, or
  `nil` if none exists), `authorize @tag, :copy?` on the destination,
  save. Collect per-row success/failure (failed ones are *not* retried
  or specially explained - a row whose catalog reference resolved to
  `nil` simply fails the model's own presence validation here, same "let
  validation speak for itself" decision as the single-copy case), flash
  a summary count, redirect to `discipline_tagables_path(@discipline,
  tagable_type: @type)`.

### B3. Views

- `_row.html.erb`/`show.html.erb` for tagables: add a "Copy" nav button
  next to the existing Edit/Delete buttons on show
  (`app/views/electrical/motors/show.html.erb` etc.), gated by `policy(@tag).copy_from?`,
  linking to `new_discipline_tagable_path(@discipline, tagable_type:
  @type, copy_from_tag_id: @tag.id)`. New `ACTION_CONFIG` entry
  `copy_tagable` in `app/helpers/navigation_helper.rb` (icon/color - e.g.
  `bs_icon: "files"`), plus a label/help_text branch matching the existing
  `edit_tagable`/`delete_tagable` pattern, and a new `actions.copy` locale
  key (check it doesn't already exist from `nav_button`'s own `:import`
  entry's neighbors - likely needs adding per locale).
- Index page "New Button (Right)" block (the same anchor comment
  `Import::Generator#inject_index_view_button` already locates): tagables
  always have both import methods available, so this becomes the
  two-item Import dropdown described under "UI - Import entry point"
  above, with "From project" as its second item, gated by
  `policy(@discipline.tags.build).copy?`, linking to the new
  `copy_discipline_tagables_path(@discipline, tagable_type: @type)`.
  **Status: done, all 9 real tagable views - see the status note under
  "UI - Import entry point" above.**
- New `copy.html.erb`/`_copy_picker.html.erb`/checkbox-enabled listing
  views under each tagable's own view directory - or, since every tagable
  shares `TagablesController`, a single generic
  `app/views/tagables/copy.html.erb` + `_picker.html.erb` (tagables have
  no view directory of their own normally - confirmed `TagablesController`
  always renders from `@resource_class.model_name.collection`, but the
  copy picker/candidate-list step is generic enough to not need a
  per-model override the way show/index do) rendered directly, reusing
  `@resource_class.model_name.collection`'s existing `_row.html.erb` for
  the candidate rows via a `copy_mode: true` local.

### B4. Tests

Done, under different names than originally sketched here (correcting
the stale `test_copy_single`/`test_copy_bulk` placeholder names below -
searching for those literal names finds nothing): shared copy/bulk-copy
test coverage lives in `test/helpers/tagable_controller_tests.rb`
(`TagableControllerTests` - e.g. `test_accredited_user_can_prefill_new_form_by_copying_a_resource_in_the_same_project`,
`test_accredited_user_cannot_copy_from_a_resource_in_another_project`,
`test_copy_picker_lists_other_projects_but_not_the_current_one`,
`test_accredited_user_can_bulk_copy_selected_resources_from_another_project`,
`test_bulk_copy_retries_past_a_dud_tagable_id_automatically`) and
`test/helpers/tagable_system_tests.rb` (`TagableSystemTests` -
`test_accredited_user_can_navigate_to_copy_form_from_show`,
`test_accredited_user_can_bulk_copy_from_another_project`). Confirmed
included in all 9 real tagable models' own `*_controller_test.rb` and
`*_system_test.rb` files (`Cable`, `Electrical::Switchboard`/`SocketCct`/
`Heater`/`Motor`/`LightCct`, `Instrument::PressureTransmitter`/
`PressureGauge`/`TemperatureGauge`).

## Part C - Generic for scaffold-generated resources

### C1. Single copy - unconditional, in the shared base controller

Reversed from the original design: single copy is no longer gated by any
generator flag at all. It's implemented once, directly in the shared
`NestedResourcesController#new_resource` action that every
scaffold-generated nested-resource controller already inherits (the same
base B1 modifies for tagables' own `TagablesController#new`) - so every
scaffolded model gets it automatically, with no per-model generator
step, exactly mirroring how tagables already get it unconditionally in
Part B1.

`NestedResourcesController#new_resource` gains the same `copy_from_id`
param handling B1 adds to `TagablesController#new`, addressed
generically:

```ruby
if params[:copy_from_id].present?
  source = policy_scope(resource_class).find_by(id: params[:copy_from_id]) ||
    resource_class.find_by(id: params[:copy_from_id])
  raise ApplicationController::ConflictError, :out_of_scope if source.nil?
  authorize source, :copy_from?
  exclude_fk = resource_class.column_names.find { |c| %w[discipline_id project_id].include?(c) }
  @resource.assign_attributes(Copyable.attributes_for_copy(source, exclude_fk: exclude_fk))
  @resource.assign_attributes(Copyable.resolve_catalog_references(source, @discipline))
end
```

The second `assign_attributes` call is Part A3's catalog-reference
resolution, generically detected by reflection - no per-model wiring
needed here beyond what A3 already describes.

The show-page "Copy" button itself is likewise unconditional -
`scaffold`'s `show.html.erb` template always includes it (no
`<%- if @copy -%>` wrapper, unlike the earlier design), gated only by the
existing `copy_from?`/`new?` policy checks at render and request time,
never by a generator option. `Document` stays excluded per its own
documented special case (no direct discipline/project column) until it
gets its own override.

### C2. `CopyableResource` controller concern (the from-project import method)

Reused the pre-existing `app/controllers/concerns/copyable_resource.rb`
rather than writing a new concern - it already had this exact shape
(mirrors `Importable`'s own: plain actions, host controller's own
`before_action`s resolve `@parent`/`@project`), just bundled together
with single copy's own logic. Trimmed to the from-project method only -
single copy's `after_build_hook`/`copy_from_source_resource` moved out
into `NestedResourcesController` itself (C1), unconditional. The
remaining `copy_resource`/`create_copies_resource`/
`setup_copy_picker`/`setup_copy_candidates`/`copy_selected_resources`
now also call `Copyable.resolve_catalog_references(source, @parent)`
before saving, matching A3's resolve-or-nil-and-let-validation-fail
behavior (`@parent` is always the destination Discipline here - this
method is discipline-nesting only, see C3).

### C3. `ScaffoldGenerator`'s `--import` flag was actually newly built, not reused

The original premise here was wrong: no scaffold-time `--import` flag
existed before this session at all - only `--copy` (bulk-copy only,
discipline-nesting only) and the separate retrofit generator
`project_assistant:import` (from-file only). Confirmed by grep before
writing any code, and corrected with the user rather than silently
assumed.

What was actually built: `lib/generators/project_assistant/scaffold_generator.rb`'s
`class_option :copy` was renamed to `class_option :import`, with two
derived ivars set by `#validate_import`/`#validate_import_fields`:

- `@from_file_import` - true whenever `--import` is given at all.
  Restricted to `--nesting=project`/`--nesting=discipline` (any other
  nesting aborts the generator - no established import pattern for
  `:tag`/`:document`/`:issue`/`:none`/tagable, even in the retrofit
  generator this half is modeled on). For `--nesting=project`, also
  requires an explicit `discipline:references` field in the field list
  (checked after `#resolve_fields`, since it needs `@association_fields`) -
  the generated importer always resolves/authorizes against a
  discipline, even for a project-wide import, and a `:project`-nested
  model has no discipline association otherwise. For `--nesting=discipline`
  this is automatic (the nesting's own `belongs_to :discipline` already
  provides it).
- `@bulk_copy` - true only when `@from_file_import && @nesting == :discipline`
  (`CopyableResource`'s own candidate-list/picker logic is discipline-only).

From-file import at scaffold time needed its own column-stub derivation
(`ScaffoldHelper#column_stub`/`#non_discipline_fks`/`#required_headers`/
etc.), since `ImportHelper#import_column_stub_for` reflects on
`model_class.columns` - a live DB table that doesn't exist yet at
scaffold-generation time (no migration has run). Derived from
`@attribute_fields`/`@association_fields` instead, in-memory - same
shape, same exclusions. The generated `app/services/import/#{import_key}.rb`
itself (`resolve_discipline!`/`column_definitions`/`authorize!`) needed
no scaffold-specific version at all - it's already nesting-generic -
but ended up **duplicated** as `scaffold/templates/import_service.rb.erb`
rather than shared via Thor `source_paths` pointing at
`ImportGenerator.source_root`: that approach was tried first and
silently shadowed `ScaffoldGenerator`'s own `system_test.rb.erb`/
`controller_test.rb.erb` templates, since both generators happen to
have templates with those exact filenames - confirmed the hard way via
a real test failure (asserted content from the wrong generator's
template) before reverting to a plain duplicate.

Also built: `IMPORTABLE_ATTRIBUTES` written directly into the model
(scaffold generation already knows every field's label/requiredness up
front, unlike the retrofit generator, which only ever prints a manual-
TODO suggestion since it has to intersect against a live controller's
permit list after the fact - confirmed with the user rather than
assumed); starter service/controller/system tests for the import flow,
mirroring retrofit's own `create_fixture_and_tests` step but adapted to
scaffold's own single (not dual project+discipline) nesting and its own
`ControllerTestHelper`/`SystemTestHelpers` setup conventions rather than
retrofit's separate `TestSetupHelpers` usage.

The from-file and from-project methods share one UI entry point via the
`import_button` helper (built earlier this session for tagables),
naturally merging into a dropdown when both apply (`--nesting=discipline`)
and falling back to a plain button when only one does
(`--nesting=project`). `show.html.erb`'s single-copy button and
`NestedResourcesController`'s single-copy handling are unconditional
regardless (C1) - not part of `--import` at all.

**Known, deliberately out-of-scope gap surfaced during this work**: a
`--nesting=discipline` scaffold model has no automatic `has_many` added
to `Discipline` for it (unlike `--nesting=project`'s own
`#edit_project_model_file`, which does add one to `Project`) - meaning
`NestedResourcesController#new_resource`/`#create_resource`'s
`@parent.public_send(resource_class.model_name.plural).build` would
fail for any `--nesting=discipline` model generated by this tool today,
import or not. Pre-existing, not introduced by this session's work
(confirmed via grep) - `CableType`, the only real `:discipline`-nested
model in the app, is hand-written, not scaffold-generated, so this
gap has apparently never been hit for a genuine scaffold-generated
model. Flagged here rather than silently fixed or silently ignored;
out of scope for this plan.

### C4. Retrofitting the from-project method onto an already-scaffolded model - deliberately skipped

Considered extending `project_assistant:import` (the existing retrofit
generator for the from-file method) to also retrofit the from-project
method's `Copyable` include/routes/policy/view wiring onto a model that
was scaffolded before this feature existed, but skipped: a `grep -rl
"include Importable" app/controllers/` turned up only
`tags_controller.rb`/`tagables_controller.rb` - tagable infrastructure,
not any scaffold-generated discipline resource - meaning
`ImportGenerator`'s own retrofit path has never actually been exercised
for its own original (from-file) purpose in this codebase, let alone a
second method on top of it. Extending the retrofit generator for a need
that hasn't materialized once for its simpler existing case is
premature abstraction. If a model does need the from-project method
added after already being scaffolded without `--import` (or with only
the from-file half retrofitted), do it as a manual one-off edit (add the
`Copyable` include, routes, and policy/view wiring by hand) rather than
extending the generator for it. Revisit only if this need recurs enough
to justify it.

## Part D - Docs

`docs/GENERATORS.md` had no prior `--import`/`--copy` documentation at
all - done (not an update to pre-existing text): added a new "#### Import
Option" subsection under the scaffold generator's "### Specification",
documenting the `--import` flag's full scope - both methods (from-file
wizard and from-project bulk copy), the nesting restriction (`project`/
`discipline` only), the `discipline:references` field requirement for
`--nesting=project`, the generated files, the `IMPORTABLE_ATTRIBUTES`
auto-write behavior, and the non-discipline-FK exclusion. Single copy
(Part C1) needed no mention there since it's unconditional/always
generated, with no flag at all - it's documented instead via the show
page's own existing behavior, nothing generator-specific to say. No
retrofit-generator section needed - Part C4 was deliberately skipped.

Done, with the developer's explicit permission for this specific edit
per CLAUDE.md's protected-docs rule (asked for and given separately from
having discussed/implemented the feature): updated
`docs/ROLES_AND_PERMISSIONS.md`'s already-written `#copy` paragraph to
name the actual two methods - `copy?` (destination side) and
`copy_from?` (source side) - matching the real implementations in
`DisciplineResourcePolicy`/`ProjectResourcePolicy`.

## Verification

1. New/updated policy tests for `copy?`/`copy_from?` on
   `DisciplineResourcePolicy`/`ProjectResourcePolicy` and `TagPolicy`.
1. `bin/rails test test/models/...` for any touched model, one file at a
   time per CLAUDE.md, including new coverage for
   `Copyable.resolve_catalog_references` (Part A3) against `Cable`: a
   matching `CableType` already existing in the destination discipline
   resolves to its id; no match resolves to `nil` and the subsequent
   save fails the ordinary presence validation rather than crashing or
   silently miscopying; `code`/`spec_summary` are confirmed excluded
   from the match so two otherwise-identical cable types with different
   generated codes still match.
1. `bin/rails test test/controllers/electrical/motors_controller_test.rb`-
   style additions for the new tagable actions.
1. `bin/rails test test/system/...` additions covering: single-copy
   button → pre-filled form → save; from-project picker → select →
   commit → redirect with summary flash; the Import dropdown shows both
   "From file" and "From project" whenever `--import` is enabled, and
   shows nothing when it isn't.
1. `bin/rails test test/generators/scaffold_generator_test.rb` (coverage
   that `--import` now also generates the from-project method, plus
   coverage that single copy is generated unconditionally with no flag
   at all) - done, 49/49 passing, including assertions that the
   from-file method's own auxiliary files (`import.html.erb`, the CSV
   fixture, and the three generated `import_*_test.rb`/
   `import_system_test.rb` starter tests) actually get created, for both
   `:discipline` and `:project` nesting, with nesting-appropriate content
   (e.g. `:project`'s controller test uses `setup_projects_and_users`,
   never `setup_controller_test`). No `copy_generator_test.rb` - Part C4
   (retrofit generator) was deliberately skipped.
1. `bin/rails zeitwerk:check` after adding the new `Copyable`
   concern/model files.
