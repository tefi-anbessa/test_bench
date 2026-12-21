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
2. **Bulk copy from another project** - mirrors the existing
   spreadsheet-Import wizard's *shape* (pick a source → filtered/
   searchable list with checkboxes → commit) but not its machinery -
   Import's column-mapping/dry-run/background-batch infrastructure exists
   to handle an arbitrary uploaded file's unknown headers; a copy's
   source is already a structured record of the exact same model as the
   destination, so there's no mapping step to run at all. This needs new
   authorization: a `copy_from?` permission allowing show-level access to
   a record in a project other than `current_project`.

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
all, unlike Import, since there's no column-mapping layer to generate),
and make it **opt-in** for scaffold-generated resources via a generator
flag - available both at initial `scaffold` generation time and via a
separate retrofit generator for models that already exist, mirroring how
`project_assistant:import` already retrofits `#import` onto an existing
model (`lib/generators/project_assistant/import_generator.rb`). That
generator's own `Shared::ImportHelper` comment already names this exact
dual-path intent for `--include-import` on `ScaffoldGenerator` as
"planned" - Copy follows the same architecture now, for both paths at
once.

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
assumed to work.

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

### A3. Extract shared generator-injection helpers

`lib/generators/project_assistant/import_generator.rb` has several
private methods with no actual import-specific logic -
`rewrite_routes_section`, `routes_section`, `extend_before_action`,
`pad_lines`, `abort_with`. The new retrofit `CopyGenerator` (Part D) needs
the exact same regex-injection machinery. Extract these into a new
`lib/generators/project_assistant/shared/generator_injection_helper.rb`
module, included by both `ImportGenerator` and `CopyGenerator`, rather
than duplicating ~150 lines. `ImportGenerator` itself is refactored to
use the extracted module (behavior-preserving - verified by re-running
its own existing generator test afterward).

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
end
```

(`policy_scope(Tag)` alone won't find a cross-project tag - falls back to
a plain `Tag.find_by` since `copy_from?` itself re-validates access; this
mirrors how `import?`'s class-branch already reasons about access outside
the normal scope.)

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
  `Copyable.attributes_for_copy`, `authorize @tag, :copy?` on the
  destination, save. Collect per-row success/failure (failed ones are
  *not* retried or specially explained - same "let validation speak for
  itsef" decision as the single-copy case), flash a summary count, redirect
  to `discipline_tagables_path(@discipline, tagable_type: @type)`.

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
  `Import::Generator#inject_index_view_button` already locates) gets a
  third "Copy from another project" entry, gated by `policy(@discipline.tags.build).copy?`,
  linking to the new `copy_discipline_tagables_path(@discipline,
  tagable_type: @type)`.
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

New `test_copy_single`/`test_copy_bulk`-style macros in
`test/helpers/model_test_macros.rb` or a new
`test/helpers/tagable_system_tests.rb` addition (mirroring how
`test_ransackable_search` etc. are already shared there), covering: same-
project single copy pre-fills the form; cross-project single copy is
rejected without `copy_from?`; bulk copy creates the selected records
under the current discipline with fresh tags; a copy that fails
uniqueness validation shows the normal form error, not a crash. Wire into
each of the existing tagable model/system test files (same 5+ files
touched for ingress protection, plus others as time permits).

## Part C - Generic opt-in for scaffold-generated resources

### C1. `Copyable` controller concern

New `app/controllers/concerns/copyable.rb`, mixed into a model's own
generated controller (mirrors `Importable`'s shape exactly - plain
actions, host controller's own `before_action`s resolve `@parent`/
`@project`):

```ruby
module Copyable
  extend ActiveSupport::Concern

  def copy
    if params[:source_project_id].blank?
      setup_copy_source_picker
    else
      setup_copy_candidates
    end
  end

  def create_copies
    ...
  end
end
```

Structurally the same three concerns as B2's tagable version, just
addressed at `@parent.public_send(resource_class.model_name.plural).build`
instead of `@tag.build_tagable`, and excluding the resource's own
structural FK (resolved via `resource_class.column_names & %w[discipline_id project_id]`)
from `Copyable.attributes_for_copy`.

### C2. Scaffold generator flag (initial generation)

One bundled flag (not split single/bulk - tagables don't split them
either, no reason scaffold resources should): `lib/generators/project_assistant/scaffold_generator.rb`
gets `class_option :copy, type: :boolean, default: false`. Templates
(`controller.rb.erb`, `policy.rb.erb`, `routes` insertion, `show.html.erb`,
`index.html.erb`) get `<%- if @copy -%>` conditional blocks mirroring the
existing `@ip_fields.any?` conditional style already used for
`IngressProtected` - `scaffold_helper.rb` gains an `@copy` ivar set from
`options[:copy]` in `field_sets` (or wherever `@ip_fields` is set).

### C3. Retrofit generator `project_assistant:copy`

New `lib/generators/project_assistant/copy_generator.rb` + `lib/generators/project_assistant/shared/copy_helper.rb`
(pure content-generation, no ivars - same split `ImportHelper` already
models), mirroring `ImportGenerator` closely:

- `class_option :nesting` (same comma-separated project/discipline
  contexts as `ImportGenerator`).
- Validates the model/policy/controller exist and don't already have
  `Copyable` included.
- Injects `include Copyable` + any needed `before_action`s into the
  controller (reusing the extracted `Shared::GeneratorInjectionHelper`
  from Part A3).
- Injects `copy`/`create_copies` collection routes via the same
  `rewrite_routes_section` mechanism.
- Injects `copy?`/`copy_from?` into the resource's own policy file **only
  if** it overrides rather than inherits (most won't need an override at
  all, since `DisciplineResourcePolicy`/`ProjectResourcePolicy` already
  provide both from Part A1 - this generator step is a no-op in the
  common case, only relevant for a policy with bespoke `show?`/`new?`
  logic that needs a matching bespoke `copy?`/`copy_from?`).
- Injects locale keys and the index/show view buttons (same anchor-regex
  technique as `inject_index_view_button`).
- Creates a basic controller/system test file for the new actions.
- Prints a manual-TODO summary for anything it can't safely automate
  (e.g. a resource with an indirect parent association like Document,
  which this generator should explicitly refuse with a clear error
  pointing at the "Document - known special case" note above, rather than
  silently generating a broken copy feature).

## Part D - Docs

Update `docs/GENERATORS.md` with the new `--copy` scaffold flag and the
`project_assistant:copy` retrofit generator (mirroring the existing
`:ip`/`import` documentation style). Update
`docs/ROLES_AND_PERMISSIONS.md`'s already-written `#copy` paragraph to
name the actual two methods (`copy?`/`copy_from?`) once built - **requires
the developer's explicit permission before this specific edit**, per
CLAUDE.md's protected-docs rule; ask at that point rather than assuming
it's covered by having discussed the feature.

## Verification

1. New/updated policy tests for `copy?`/`copy_from?` on
   `DisciplineResourcePolicy`/`ProjectResourcePolicy` and `TagPolicy`.
2. `bin/rails test test/models/...` for any touched model, one file at a
   time per CLAUDE.md.
3. `bin/rails test test/controllers/electrical/motors_controller_test.rb`-
   style additions for the new tagable actions.
4. `bin/rails test test/system/...` additions covering: single-copy
   button → pre-filled form → save; bulk-copy picker → select → commit →
   redirect with summary flash.
5. `bin/rails test test/generators/scaffold_generator_test.rb` (new
   `--copy` flag coverage) and a new `test/generators/copy_generator_test.rb`
   mirroring `test/generators/import_generator_test.rb`'s shape, run one
   file at a time.
6. `bin/rails zeitwerk:check` after adding the new `Copyable`
   concern/model files.
