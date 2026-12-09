# Export facility (GitHub issue #2)

## Context

Issue #2 ("Export") has three distinct drivers, which happen to share a
name but are different jobs:

1. **Presentation** - formatted, human/paper-readable output (PDF/print)
   for things like purchase orders. Rails/HTML already serves live data
   adequately on screen; this is about an on-demand, on-paper rendering.
1. **Snapshotting live data into an `Issue`** - freezing a document's
   content (e.g. a load list, which is an index over live tag/discipline
   data with no fixed point-in-time copy of its own) at a given revision.
   PaperTrail was considered and rejected for this: it versions a single
   record's own attribute changes, not the result of a query across many
   related live records - this gap is part of what motivated building the
   Workflow/`Issue` engine (`.claude/plans/workflow-engine.md`,
   `35-workflows`, merged as `#77`).
1. **Transfer to other applications** - this app can't be every project's
   whole toolset; users will want to move data to other systems, typically
   spreadsheet, or JSON once a specific receiving system's shape is known.

This plan currently scopes **driver 2 only** (the snapshot mechanism).
Drivers 1 and 3 are deferred - see "Explicitly deferred" below - but the
snapshot work here is expected to be reused by both later, which is why
the design choices matter beyond driver 2 alone.

## Decisions settled across discussion

1. **Snapshot format is `jsonb` in the database, not a file.** Rejected a
   JSON file (via ActiveStorage) and rejected a rendered PDF as the
   canonical frozen artifact. Reasoning: data quality is the priority
   here, format is secondary but not ignorable (see decision 8); `jsonb`
   is lossless, natively queryable/indexable in Postgres (this app is
   Postgres everywhere), and decouples the frozen *data* from however it's
   *displayed* - a rendering template can change later (even for old
   snapshots) without needing to re-freeze anything.
1. **The storage mechanism is a `DocType`-level policy, not a per-issue or
   per-snapshot-row choice.** A new field on `DocType` (name/values not
   yet decided) fixes exactly one of: data-driven (`jsonb`) or
   external-file-only (ActiveStorage reference). Every `Issue` under a
   given `DocType` always uses the same mechanism. No row-level
   mutual-exclusivity validation is planned at this stage - the `DocType`
   policy already guarantees it; mixing later, if ever needed, is an easy
   workaround rather than a redesign.
1. **The snapshot model is `Issue`-specific for now, not polymorphic**,
   even though `Workflows::TransitionEvent#issuable` is already a bare
   polymorphic association underneath. This is consistent with decision
   2: a `DocType`-driven storage mechanism only resolves for
   `Document`-backed issues at all, since `ChangeManagement::Request` has
   no `DocType`. Extending this to `Request` later would need `Request` to
   get its own answer to "what does a snapshot even mean here" - not an
   inherited one - independent of whether `Issue` itself ever becomes
   polymorphic (see `.claude/plans` history / shelved-polymorphism note:
   `Issue` stays `belongs_to :document`).
1. **Granularity is one snapshot per transition, not one per issue.** The
   snapshot hangs off `Workflows::TransitionEvent`, which already records
   who fired a transition, when, and (room for) a comment. Adding a
   snapshot there - rather than a new association on `Issue` - gives a
   complete audit trail per transition: who, when, why, and what the data
   looked like at that exact moment, as one mechanism rather than three.
1. **Storage strategy for data-driven snapshots: diff at intermediate
   transitions, full snapshot at the terminal transition (settled - see
   Open questions).** Originally proposed as "store a full snapshot at
   every transition, diff on read instead of on write" (simpler, no replay
   logic) - revisited once a real volume concern was raised. Checking
   PaperTrail's own source (`paper_trail-17.0.0`,
   `lib/paper_trail/events/base.rb`/`update.rb`) corrected the reasoning
   here: PaperTrail does **not** store diffs instead of full copies - its
   `object` column captures the record's complete attribute hash (via
   `recordable_object`/`object_attrs_for_paper_trail`) at *every single*
   create/update/destroy event, full stop. `object_changes` (the
   attribute-level delta) is a separate, additional column populated
   *alongside* that full copy, not a replacement for it. So PaperTrail's
   own, already-flagged volume concern is itself a live example of "full
   copy every event" at scale - which argues *for* avoiding repeating that
   exact pattern here, not against it: a transition doesn't rewrite a
   document's content, so adjacent full snapshots of the same large
   collection (e.g. thousands of tags' worth of load-list rows) would be
   mostly redundant copies of each other, and at expected real-world scale
   (full construction lifecycle, thousands of tags, existing PaperTrail
   volume already a concern) that redundancy is worth avoiding here even
   though the mature, widely-used reference implementation (PaperTrail)
   chose not to.
   - Row identity for diffing is free - the underlying live records
     already have stable primary keys; no new identity scheme needed.
   - The current full content must still be *computed* at every
     transition to know what changed - the saving is in what's
     *persisted*, not in generation cost.
   - The terminal snapshot is a deliberate full copy, not just "the last
     diff" - it keeps the most commonly viewed state (the final one)
     directly readable with no dependency on replay logic, and gives a
     fixed anchor point if replay logic ever has a bug.
   - Reconstructing an arbitrary intermediate state means replaying the
     diff chain from the start forward - acceptable because chain length
     per issue is short (bounded by a workflow's stage count, not by data
     volume).
1. **Replay correctness is the critical risk this design accepts**, not
   algorithmic difficulty. A bug in the diff/replay pair wouldn't just
   misrender something, it would silently corrupt the compliance record
   itself. This needs a standing round-trip test (replaying a snapshot's
   full diff chain must always reproduce its stored terminal full
   snapshot), not a one-off test written once and forgotten.
1. **Snapshots need their own schema versioning**, independent of the
   diff-vs-full storage choice. The live content generator's shape (e.g.
   what a load list contains) will change over the life of the app; each
   stored snapshot/diff needs a recorded schema version so a renderer (or
   the replay function) can interpret old and new shapes correctly,
   rather than assuming today's shape applies to historical data.
   - **Can PaperTrail's own object-building be leveraged here?** Partially,
     as an optimization, not as the system of record. For a `DocType`
     whose content rows map 1:1 onto PaperTrail-tracked records, the diff
     for an intermediate transition could be computed by querying each
     row's existing `PaperTrail::Version` history between the two
     transition timestamps, instead of generating two full states from
     scratch and comparing them - reusing storage the app already pays
     for. But two things stop this being the whole answer: (a) PaperTrail
     only tracks a single record's own attribute changes - it has no
     concept of a row entering or leaving a *derived collection* (e.g. a
     tag being reassigned out of this document's scope), so the
     content generator still owns membership-diffing regardless; (b)
     leaning on PaperTrail's own version rows as the long-term source of
     truth would couple this compliance record's durability to whatever
     retention/pruning policy PaperTrail ends up with - which is already
     in doubt (see "Explicitly deferred"). If used at all, it should only
     speed up *computing* a diff at write time; the result still needs to
     be persisted independently in this engine's own tables, not read
     live from PaperTrail at render/replay time.
1. **Presentation is load-bearing for driver 2, not a deferred nice-to-have
   of driver 1.** Choosing data-over-format (decision 1) doesn't remove
   the need to present a snapshot as something recognisable (e.g. an
   actual load list) - it just moves that need from "baked into the
   frozen artifact" to "owned by a renderer that must keep working for the
   life of every snapshot it was ever asked to display," versioned
   against decision 7.

1. **`DocType` storage-mechanism field: `:storage_type`**, a translated
   enum with values `:data_snapshot` and `:file`.
1. **Every transition records a snapshot**: an intermediate transition
   records a diff, the terminal transition records a full snapshot. This
   confirms the working assumption in decision 5 as settled, not just
   provisional.

## Reference: how existing DMS products handle this (Mayan EDMS / OpenKM)

Researched to check whether file-storage intermediate transitions have an
established pattern worth following, rather than inventing one.

- **Mayan EDMS**: stores many complete versions of a document outright -
  there is no diff-based version storage. Since 4.0, a document's
  underlying *files* are separate from its *versions* (so pages can be
  reordered/combined into a new version without re-uploading), but each
  version is still a standalone, complete artifact. Workflows attach to a
  `DocType`-equivalent, and a workflow state's action can require a **new
  version upload as the transition's response** - i.e. the frozen
  artifact for that transition is simply whichever version was current
  when it fired, matching the "just a reference to the existing
  attachment" option raised below, not a derived diff. Cabinet
  (folder) membership is tracked per-document, not per-version.
- **OpenKM**: classic check-in/check-out versioning - every save creates
  a new, complete version with an auto-assigned version number. "Compare
  versions" and "compact history" are explicit, separate, user-invoked
  operations, not part of the default save path - i.e. OpenKM's default
  is also full-copy-per-version, with diffing/pruning as opt-in
  housekeeping rather than how data is normally persisted. No documented
  coupling found between a specific workflow task and a specific document
  version requirement.

Taken together with PaperTrail's own behaviour (decision 5/7), three
separate mature systems default to **storing a full copy at every
version event**, treating diffing/compaction as optional add-ons rather
than the primary persistence model. That's useful corroborating context
for why this plan's diff-for-intermediate design is a deliberate
departure (justified by the collection-snapshot redundancy problem named
in decision 5), not an industry-standard pattern being rediscovered - and
it settles the file-storage open question below in Mayan's favour: no
new "capture" mechanism is needed for `:file`-type snapshots beyond
recording which attachment/version was current when the transition
fired.

1. **Snapshot model/table: `DataSnapshot` / `data_snapshots`** - a plain,
   un-prefixed top-level model (not namespaced under `Workflows::`,
   despite belonging to `Workflows::TransitionEvent`), matching the name
   already used informally throughout this discussion.
1. **Every transition for a `:file`-type `DocType` actively prompts for a
   file upload, with an explicit "no changes, reference the existing
   file" option** rather than silently defaulting to "unchanged" with no
   capture step at all. This goes a little further than Mayan's pattern
   (a transition *can* require a new version) - here every transition
   gets a deliberate, recorded answer about the file's state, either a
   genuinely new upload or an explicit confirmation that the prior file
   still applies, so there's never ambiguity about whether anyone
   actually checked. This mirrors the data-driven side: no transition is
   allowed to pass without an explicit capture of *something*, whether
   that's a data snapshot/diff or a file decision.

## Open questions (not yet decided)

None currently - both items above were the last open ones from this
discussion.

## Implementation plan

Grounded in this codebase's actual patterns (read directly, not assumed):
transitions already fire through a real per-transition `form_with` in
`app/views/shared/_transitions.html.erb`, with a conditional field
already proven out (`comment`, required only when
`Workflows::Transition#comment_required?`) - new fields for this feature
go in the same form. `IssuesController#perform_transition`
(`app/controllers/issues_controller.rb`) builds `Workflows::TransitionEvent`
directly (no service object), reads new fields as raw top-level params
(`params[:comment]`, not namespaced), and wraps the event save + stage
update in one `ActiveRecord::Base.transaction` - new snapshot/file logic
extends this same method, inside that transaction. `User#avatar`
(`has_one_attached :avatar`) is the only `ActiveStorage` usage in the app
today, end to end, and is the pattern this feature's `Issue#file` reuses.
The project's own scaffold/tagable/add_field generators
(`docs/GENERATORS.md`) are for direct user-facing CRUD resources -
`DataSnapshot` isn't one (like `Workflows::TransitionEvent` itself, it
has no controller, policy, or views of its own, only ever created as a
side effect of firing a transition or creating an `Issue`), so it's
built by hand; `DocType#storage_type` *is* a plain field on an existing
scaffolded model, so it's added with the generator (below).

Three scope decisions, confirmed before writing this section:

1. A `:file`-type `Issue` gets its first file at **creation**, not only
   at its first transition - there is currently no attachment anywhere
   on `Document`/`Issue` at all, so creation is where this has to start.
1. Existing `DocType` rows backfill to **`:file`** for the new
   `storage_type` column.
1. This phase builds **infrastructure only** - a placeholder content
   generator stands in for "produce this document's live content" (no
   real load-list-style generator exists anywhere in the codebase today -
   confirmed by search). Wiring a real generator to a concrete `DocType`
   is separate future work.

### 1. `DocType#storage_type`

Built with the project's own `add_field` generator
(`lib/generators/project_assistant/add_field_generator.rb`), not
hand-written:

```bash
bin/rails generate project_assistant:add_field DocType \
  storage_type:enum_translated:required:valid=file:keys=["data_snapshot","file"]
```

- `required:valid=file` is what makes this safe on an existing, possibly
  populated table - the generator refuses to add a required field with
  no `valid:` backfill value at all (it enforces CLAUDE.md's "don't
  invent defaults" rule itself, not just by convention), and `valid=file`
  is exactly the explicit backfill value decided above. The generated
  migration does add-column + backfill + `NOT NULL` in one `up`/`down`
  migration (its own established style for a non-reversible-as-`change`
  migration - see `db/migrate/20251027005729_add_project_to_discipline.rb`),
  rather than the three-migration split `compliance_strategy_id` happened
  to use by hand.
- `enum_translated` (not plain `enum`) gets the translated-select
  treatment already established by `CableType#primary_role` applied
  automatically: the model's `enum :storage_type, {...}`, a plain
  `f.select` in `doc_types/_form.html.erb`, and placeholder locale
  entries (`doc_type.storage_type` label +
  `doc_type.storage_types.{data_snapshot,file}`) in all 4 locales'
  `*.models.yml` - flagged by the generator's own docs as needing a
  manual translation pass afterward (inserted values are humanized
  placeholders, e.g. "Data Snapshot"/"File").
- Two things the generator can't know about, added by hand afterward:
  `storage_type` becomes immutable once any `Issue` of this `DocType` has
  started progressing (same reasoning as
  `Issue#workflow_immutable_once_started` - changing it after real
  data/files exist under the old mechanism would orphan or misinterpret
  them), and the placeholder content generator itself:

```ruby
# Placeholder - a real per-DocType generator (e.g. a live load list) is
# future work. This exists so the snapshot/diff/replay mechanism below
# can be built and tested end-to-end now.
def generate_snapshot_content(document)
  []
end
```

### 2. `Issue#file` (the live, current file for `:file`-type doc types)

`has_one_attached :file` on `Issue`, declared exactly like `User#avatar`.
Holds the *current* file - set at creation, only ever replaced or
reconfirmed through a transition afterward (never edited directly on the
`Issue` edit form, matching how `revision_code`/`compliance_strategy_step`
are already locked after creation).

- `issues/_form.html.erb`/`new.html.erb`: when `@document.doc_type.storage_type_file?`, render `f.file_field :file`. Required (presence validated on `Issue`, conditional on the doc type).
- `IssuesController#create_params`: add `:file` to the permitted list. `resource_params` (edit) is unchanged - the file isn't editable outside the create/transition paths.

### 3. `DataSnapshot` model and migration

New table `data_snapshots` (hand-written migration - see note above on
why this model doesn't go through a generator):

```ruby
create_table :data_snapshots do |t|
  t.references :transition_event, null: false, foreign_key: { to_table: :workflow_transition_events }
  t.boolean :full_snapshot, null: false, default: false
  t.jsonb :data
  t.string :schema_version
  t.boolean :file_unchanged, null: false, default: false
  t.timestamps
end
```

(`has_one_attached :file` needs no column of its own - it's the existing `active_storage_attachments`/`blobs` tables, same as `Issue#file`.)

`app/models/data_snapshot.rb`:

```ruby
class DataSnapshot < ApplicationRecord
  belongs_to :transition_event, class_name: "Workflows::TransitionEvent"
  has_one_attached :file

  validate :payload_matches_storage_type

  # Reconstructs this transition's full content. A full snapshot is read
  # directly; an intermediate one replays the diff chain for this issue
  # from the start. This is the one piece of this feature that silently
  # corrupts the compliance record if it's wrong (see decision 6 above),
  # so it gets a dedicated round-trip test, not just incidental coverage
  # from a controller/system test.
  def self.content_as_of(transition_event)
    snapshot = find_by!(transition_event: transition_event)
    return snapshot.data if snapshot.full_snapshot?
    chain = transition_event.issuable.transition_events
      .where(created_at: ..transition_event.created_at).order(:created_at)
    chain.each_with_object({}) { |te, state| apply_diff!(state, te.data_snapshot&.data) }
  end

  # Called from IssuesController#perform_transition inside its existing
  # transaction, once the transition itself has succeeded. Branches on
  # the owning DocType's storage_type - everything else about firing a
  # transition is unaffected either way.
  def self.capture_for!(transition_event, file: nil, file_unchanged: false)
    doc_type = transition_event.issuable.document.doc_type
    if doc_type.data_snapshot?
      full = transition_event.transition.to_stage.terminal?
      content = doc_type.generate_snapshot_content(transition_event.issuable.document)
      data = full ? content : diff(content_as_of(previous_event_for(transition_event)), content)
      create!(transition_event: transition_event, full_snapshot: full, data: data, schema_version: "1")
    else
      snapshot = create!(transition_event: transition_event, file_unchanged: file_unchanged)
      blob = file&.blob || transition_event.issuable.file.blob
      snapshot.file.attach(blob)
      transition_event.issuable.file.attach(file.blob) if file
    end
  end

  private
    def payload_matches_storage_type
      doc_type = transition_event&.issuable&.document&.doc_type
      return if doc_type.nil?
      errors.add(:data, :blank) if doc_type.data_snapshot? && data.blank?
      errors.add(:file, :blank) if doc_type.file? && !file.attached?
    end
end
```

(Shown as a concrete sketch to pin the approach down, not final code -
`diff`/`apply_diff!`/`previous_event_for` are small private helpers,
each independently unit-tested.)

Diff shape: `{"added" => [rows], "removed" => [ids], "changed" => [{"id" => ..., "from" => {...}, "to" => {...}}]}`, keyed by each row's own stable `"id"` (free, per decision 5 - the live records this would generate from already have real primary keys).

Attaching the *same blob* twice (to `Issue#file` and to the new `DataSnapshot#file`) doesn't duplicate storage - `ActiveStorage` blobs are content-addressed and reference-counted by their attachments, so the historical `DataSnapshot` attachment keeps that blob alive even after `Issue#file` is later replaced by a new upload.

### 4. `IssuesController#perform_transition`

Extend the existing method inside its current transaction block to also call `DataSnapshot.capture_for!(event, file: params[:snapshot_file], file_unchanged: params[:file_unchanged].present?)`. For a `:file`-type doc type, reject (flash alert, same pattern as the existing `alert_missing_comment` branch) when neither `params[:snapshot_file]` nor `params[:file_unchanged]` is present - this check applies to every transition on a `:file` doc type, not a per-transition flag like `comment_required?`.

### 5. Views

`app/views/shared/_transitions.html.erb` - inside the existing `form_with` (add `multipart: true`), when `issuable.document.doc_type.file?`, add a file field (`snapshot_file`) and a "no changes" checkbox (`file_unchanged`). `app/views/shared/_transition_history.html.erb` - a minimal indicator per past event (e.g. a download link if `event.data_snapshot.file` is attached) - actually *presenting* a data snapshot's content is driver 1, out of scope here. New locale keys in all 4 locales' `*.views.yml`: `issues.show.transition_file_unchanged` label, plus the missing-file-decision validation alert text.

### 6. Tests

- `test/models/doc_type_test.rb`: `storage_type` presence/enum (from the generator), immutability once an issue has started progressing, `generate_snapshot_content` placeholder.
- `test/models/data_snapshot_test.rb`: `payload_matches_storage_type` for both branches; **the round-trip test** - a short fabricated chain of intermediate diffs plus a terminal full snapshot, asserting `content_as_of` reconstructs the right state at every point in the chain, not just the terminal one.
- `test/controllers/issues_controller_test.rb`: `create` with/without `:file` depending on doc type; `perform_transition` auto-creates a `DataSnapshot` (full vs. diff by terminal-ness) for a `:data_snapshot` doc type; for a `:file` doc type - new upload replaces `Issue#file` and captures a snapshot, "unchanged" confirmation captures a snapshot referencing the same blob without a new upload, providing neither is rejected.
- `test/system/issues_system_test.rb`: extend with a `:file`-type doc type flow - creating an issue with an uploaded file, firing a transition with a replacement upload, firing one with "unchanged" confirmed (Capybara `attach_file`, following `fixture_file_upload`'s existing asset-file convention from `users_controller_test.rb`).
- `test/factories/data_snapshots.rb`: new factory.

### Verification

1. Ask the developer to run the new migration(s) (`bin/rails db:migrate`) and paste back the output - never run migrations directly.
1. `bin/rails test test/models/doc_type_test.rb`
1. `bin/rails test test/models/data_snapshot_test.rb` (the round-trip test is the one that actually matters here)
1. `bin/rails test test/controllers/issues_controller_test.rb`
1. `bin/rails test test/system/issues_system_test.rb`

(each run as its own invocation, per CLAUDE.md - never combined)

## Explicitly deferred

- **Driver 1 (presentation/reports)**: no generic "export any resource to
  PDF" system planned. Should start narrow (one concrete `DocType`'s
  renderer) rather than a speculative generic abstraction, and is
  expected to reuse the renderer driver 2 needs anyway (decision 8).
- **Driver 3 (transfer to other systems)**: CSV/XLSX of an already-scoped
  listing (reusing existing Pundit-scope + Ransack-filtered queries) is
  low-risk and could be built independently at any time. JSON export
  should wait for a specific receiving system's schema to be known,
  rather than guessing a shape with no real consumer - a frozen `jsonb`
  snapshot from driver 2 could double as a ready-made export of one
  specific issue's data once it exists, but the two needs shouldn't be
  forced into one artifact.
- **ActiveStorage production-hosting concerns** (surfaced while
  investigating the current setup, not specific to this plan): the app
  already uses local `Disk` service everywhere (dev/test/production),
  not a CDN - the commented S3/GCS/Azure blocks in `config/storage.yml`
  are inert default boilerplate, never enabled. The real gap for a
  self-hosted production deployment is operational, not configuration:
  `storage/` needs its own backup strategy (separate from the Postgres
  dump), and needs a persistent volume if ever deployed via a container
  (Kamal/Docker), or attachments are silently lost on every redeploy.
- **Whether `Document`'s own PaperTrail versioning is worth keeping at
  all** - raised earlier this session as an open doubt, and raised again
  here as a related (but separate) volume concern. Not resolved by this
  plan.
