# Issue workflow engine (generic, polymorphic; v1 wired to `Issue`)

## Context

`Issue` today is a stub (`code`/`reason`, flagged in `docs/ROLES_AND_PERMISSIONS.md`
as awaiting "a full rethink"). PaperTrail records every change to the data
but captures no reasoning, checks, or approvals - the gap this app needs to
close to support ISO 9000-series compliance. This plan adds a workflow
engine (stages + transitions, defined as data, not a gem-based state
machine - state machine gems were evaluated earlier and rejected as too
rigid) and wires it to `Issue` first. It's built polymorphic from the start
so `ChangeManagement::Request` can be wired to it later without rework.

A first version of this engine was already built and committed (`7432203`,
"Add polymorphic workflow engine..."). This revision corrects two design
issues found reviewing that work before building the admin UI (section 6)
on top of it:

1. `ComplianceStrategy` was built as data copied into every project, like
   `Discipline`. It shouldn't be - it represents standard practice (ISO
   19650's suitability-code system, and ordinary PLM/QMS workflow-template
   libraries, both keep this kind of definition as one shared, global
   thing, not something every site silently forks its own copy of).
1. `required_role` was put on `WorkflowTransition`, not `WorkflowStage`.
   That lets different exits from the *same* stage demand different
   decision-makers, so whichever eligible user acts first - on whichever
   transition they pick - decides the outcome, with nobody actually
   "owning" the stage in between.

The committed code also used flat class names (`WorkflowStage`,
`WorkflowTransition`, `WorkflowTransitionEvent`, `ComplianceStrategyStep`)
instead of the nested-module names this plan specified from the start,
mirroring the `ChangeManagement::Request` convention already in this
codebase. That was never an open design question - it's a deviation from
what the plan already said, and this revision corrects it.

The namespace is **`Workflows`/`ComplianceStrategies` (plural), not
`Workflow`/`ComplianceStrategy` (singular)** - i.e. `Workflows::Stage`,
`Workflows::Transition`, `Workflows::TransitionEvent`,
`ComplianceStrategies::Step`. This was itself a correction made mid-build:
the first attempt nested these under the singular model classes
(`Workflow::Stage`), which immediately failed with `TypeError: Workflow is
not a module` - `Workflow` is already a real `class` (it has its own
table, validations, `#clone_for`), and Ruby won't let a `class` be reopened
with the `module` keyword. [This Bullet Train article on Rails model
namespacing](https://blog.bullettrain.co/rails-model-namespacing/),
read partway through this session, names the actual rule being violated:
*"Don't put models that represent the subject of a namespace in their own
namespace."* Its examples always keep the namespace plural and the
subject singular (`Subscription`, `Subscriptions::Plan`) as two separate
constants - the namespace is never also a model. `ChangeManagement`
already follows this in this codebase (a bare module, never a model
itself); `Workflows`/`ComplianceStrategies` now do too. Concretely:

- Two new bare namespace modules, `app/models/workflows.rb`/
  `app/models/compliance_strategies.rb`, holding only
  `self.table_name_prefix` (`"workflow_"`/`"compliance_strategy_"`) -
  mirroring `ChangeManagement`'s own role exactly, so the already-migrated
  flat table names (`workflow_stages`, `compliance_strategy_steps`, ...)
  don't need to change.
- Each model moves into its own file under that namespace
  (`app/models/workflows/stage.rb`, `.../transition.rb`,
  `.../transition_event.rb`, `app/models/compliance_strategies/step.rb`),
  defined with the compact `class Workflows::Stage < ApplicationRecord`
  form (not a `module ... class ... end` block) - this only qualifies the
  new class's name, so it never attempts to reopen anything. `Workflow`/
  `ComplianceStrategy` (singular) stay ordinary, separate models with no
  namespacing responsibility of their own.
- i18n keys use the slash form Rails' `model_name.i18n_key` actually
  produces for a namespaced model, with the namespace segment kept
  plural: `workflows/stage`, `workflows/transition`,
  `workflows/transition_event`, `compliance_strategies/step` - not
  `workflow/stage` (singular) and not the old flat `workflow_stage`.

Decisions settled across discussion, carried into this plan:

1. Full graph flexibility - a stage defines all its own outgoing
   transitions (not a simple forward/backward list); each transition names
   its target stage, and the stage it leaves from names the role required
   to leave it.
1. Transition **definition** (fixed by the workflow) is separate from a
   transition **event** (one instance: who, when, optional comment).
1. v1 ships single-actor transitions only. Multi-actor/parallel transitions
   (needing more than one distinct sign-off before a stage can be left)
   are a known future layer, not built now - see Known limitations.
1. `compliance_strategy` is built now: a `DocType` alone can't determine
   the right workflow, because different milestones in a document's life
   (e.g. "Issued for Design" vs "Issued for Construction") need different
   rigor. `ComplianceStrategy` defines an ordered sequence of milestones,
   each naming the `Workflow` that governs reaching it.
1. `ComplianceStrategy`/`ComplianceStrategyStep` are global, project-optional
   system resources (like `Workflow`/`SourceFormat`), not rows copied into
   every project - the thing they define is standard practice, and letting
   every project fork its own copy undermines the point of calling it a
   standard.
1. Project-level customization lives at the `Workflow` layer, not the
   `ComplianceStrategy` layer. A project needing a genuinely bespoke graph
   - e.g. a cross-discipline interface review that needs sign-off from
   exactly two disciplines, not one and not all - clones a standard
   `Workflow` into its own project-owned copy and edits that freely, rather
   than forking the compliance strategy that points at it.
1. `required_role` lives on `WorkflowStage`, not `WorkflowTransition` - a
   stage names who's responsible for leaving it, and every transition out
   of it shares that one decision-maker. An optional `discipline_id` on the
   stage lets it pin a specific discipline's role-holders (e.g.
   "Instrumentation's checker") independent of whichever discipline the
   issuable itself belongs to - needed for a stage that isn't really about
   the issuable's own discipline at all.
1. An "Organization" layer above `Project` was raised and explicitly
   deferred - not touched here.
1. Export/snapshot "freeze a document artifact" work is explicitly **not**
   part of this plan, but see Known limitations for the one compatibility
   note that keeps this plan from boxing that work in later.

## 1. Workflow engine models

- `Workflow` (`app/models/workflow.rb`) - unchanged: `belongs_to :project,
  optional: true` (nil = built-in/global); `name`; `code` (stable key,
  looked up from the compliance-strategy constants below); `has_many
  :stages, class_name: "Workflows::Stage"`.
  - New: `#clone_for(project)` - deep-copies this workflow's stages and
    transitions into a new, `project`-owned `Workflow` with the same
    `code` (fresh rows throughout, no shared state with the original).
    This is the "bespoke, but seeded from a standard" mechanism: a project
    needing a custom graph clones the standard one with the relevant
    `code` and edits its own copy from there. Mirrors the
    seed-then-edit instinct `Discipline.create_selected_for_project`
    already uses, just invoked on demand per-workflow instead of
    automatically for every project at creation - most projects use the
    standard graph unchanged, so only the ones that actually need a
    bespoke version clone one.
- `Workflows` (`app/models/workflows.rb`) - a bare namespace module, never
  a model itself (see Context) - just `self.table_name_prefix` returning
  `"workflow_"`, so `Workflows::Stage`/`Workflows::Transition`/
  `Workflows::TransitionEvent` resolve to the already-migrated flat table
  names.
- `Workflows::Stage` (`app/models/workflows/stage.rb`, table
  `workflow_stages`) - `belongs_to :workflow`; `name`; `position` (display
  order only); `initial` (boolean, exactly one per workflow, validated as
  today).
  - New: `required_role` (string - validate inclusion in
    `Role.valid_roles_for(Discipline)`, reusing the discipline-scoped role
    list already in `config/constants/role.yml`, moved here from
    `Workflows::Transition`).
  - New: `belongs_to :discipline, optional: true` - nil means "resolve
    against the issuable's own discipline" (today's behavior, no
    regression for the ordinary single-discipline case); set means "this
    stage's responsible role-holder is scoped to this specific discipline
    regardless of the issuable's own" - what a cross-discipline interface
    stage needs.
  - `has_many :transitions, class_name: "Workflows::Transition",
    foreign_key: :from_stage_id`
  - `has_many :incoming_transitions, class_name: "Workflows::Transition",
    foreign_key: :to_stage_id`
- `Workflows::Transition` (`app/models/workflows/transition.rb`, table
  `workflow_transitions`) - `belongs_to :from_stage`/`:to_stage`, both
  `class_name: "Workflows::Stage"`; `name` (button label);
  `comment_required` (boolean, default false); same-workflow validation
  as today.
  - Removed: `required_role` (moved to `Workflows::Stage` above). A
    transition is now purely a labeled edge - who may fire it is entirely
    a property of the stage it leaves.
- `Workflows::TransitionEvent` (`app/models/workflows/transition_event.rb`,
  table `workflow_transition_events`) - unchanged: `belongs_to
  :transition, class_name: "Workflows::Transition"`; `belongs_to :issuable,
  polymorphic: true`; `belongs_to :user`; `comment` (nullable, required
  when `transition.comment_required?`); validates `transition.from_stage
  == issuable.current_stage`; never destroyed once created.

## 2. ComplianceStrategy models

- `db/seeds/compliance_strategies.rb` - plain Ruby, not
  `config/constants/*.yml`. The YAML/Constants system is for things
  consulted repeatedly at runtime (role validation, dropdowns, the
  Discipline registry); this data is read exactly once, to create
  ordinary rows, and nothing afterwards ever looks it up again -
  `ComplianceStrategy.standard_options`/`#registry_entry` had exactly one
  caller in the whole app (the one-shot seed migration) and have been
  removed along with the YAML file they read. Migrations aren't the
  destination either - this developer discards old migrations
  periodically, so data living only in migration history would vanish on
  a fresh database built from a post-squash `schema.rb`. `db/seeds.rb`
  (required from, via `require_relative "seeds/compliance_strategies"`)
  is migration-independent and idempotent (`rails db:seed` is always
  safe to re-run), so it's the durable home for this catalog going
  forward. Still a seed-once catalog conceptually, system-wide, not
  installed per project.
- `ComplianceStrategy` (`app/models/compliance_strategy.rb`):
  - **Drop `project_id`/`belongs_to :project` entirely** - no association
    to `Project` at all, matching `SourceFormat` (which has none either -
    "not project related, so any entry is available to all," per its own
    comment). Earlier drafting of this revision carried over `belongs_to
    :project, optional: true` mechanically from `Workflow`'s shape, but
    that association is only load-bearing on `Workflow` because `#clone_for`
    actually creates project-owned rows and `ComplianceStrategies::Step#
    workflow_for` looks them up. Nothing creates a project-owned
    `ComplianceStrategy` anywhere in this plan - project customization was
    deliberately pushed down to `Workflow` instead (see Decisions) - so a
    `project_id` column here would never be anything but `nil`. What a
    strategy applies to is a `DocType`-level fact (what kind of document
    this is), not a project-level one; `DocType belongs_to
    :compliance_strategy` (section 2 retrofit, unchanged) is where that
    actually gets expressed.
  - `has_many :steps, -> { order(:position) }, class_name:
    "ComplianceStrategies::Step"`.
  - `code` uniqueness is simply `uniqueness: true`, no scope - there's
    only ever one namespace now.
  - Remove `.install_standard_for_project` entirely, and remove `Project#
    after_create :install_compliance_strategies`. The standard catalog
    entries get seeded once as global rows (a migration/seed task, the
    same way the one "Simple Review" `Workflow` is already seeded once,
    not per project) - there is no more per-project copy step to run.
  - `locked_for_editing?` keeps its current definition (`DocType.exists?`/
    `Issue.exists?` referencing it) unchanged in code - it was never
    actually project-scoped - but now carries more weight: editing a
    locked strategy would affect every project referencing it, not one.
- `ComplianceStrategies` (`app/models/compliance_strategies.rb`) - a bare
  namespace module, never a model itself (see Context) - just
  `self.table_name_prefix` returning `"compliance_strategy_"`, so
  `ComplianceStrategies::Step` resolves to the already-migrated
  `compliance_strategy_steps` table.
- `ComplianceStrategies::Step` (`app/models/compliance_strategies/step.rb`,
  table `compliance_strategy_steps`):
  - `belongs_to :workflow` keeps pointing at one concrete `Workflow` row -
    the standard/global implementation for that milestone - unchanged.
  - New: `#workflow_for(project)` - `Workflow.find_by(code: workflow.code,
    project: project) || workflow`. Resolves to a project's own
    cloned/bespoke workflow for that milestone's code if one exists (see
    `Workflow#clone_for` above), else falls back to the shared standard.
    This is the hook point for project customization - the strategy and
    its steps never change; only which concrete `Workflow` a given project
    resolves to, by matching `code`.
- `DocType` retrofit, simplified now that there's no per-project install
  step to account for:
  1. Add `compliance_strategy_id` nullable on `doc_types`.
  1. Seed the one global `ComplianceStrategy` ("Simple Review", one step)
     and the one global `Workflow` ("Simple Review": Draft → Checking →
     Approved; `required_role` moved onto the stages - `designer` on
     Draft, `checker` on Checking) in the same migration.
  1. Data migration: backfill every existing `DocType` to that one shared
     `ComplianceStrategy` row directly - no per-project lookup needed,
     there's only one row.
  1. Add the `NOT NULL` constraint on `doc_types.compliance_strategy_id`.

## 3. `Issue` integration

- `Issue` associations unchanged except the `class_name:` strings now
  point at the nested classes: `belongs_to :compliance_strategy_step,
  class_name: "ComplianceStrategies::Step"`; `belongs_to :current_stage,
  class_name: "Workflows::Stage"`; `has_many :transition_events, as:
  :issuable, class_name: "Workflows::TransitionEvent"`.
- New: `belongs_to :workflow, optional: true` - an explicit per-issue
  override. See the "per-issue workflow override" follow-up fix below for
  why this landed here rather than anywhere upstream in the catalog chain.
- `#effective_workflow` - `workflow || compliance_strategy_step.workflow`.
  Everything that needs "the workflow this issue is actually running" (the
  `current_stage` default on create, `Workflows::TransitionPolicy`, any
  future display of the graph) calls this, never `compliance_strategy_step
  .workflow` directly.
- On create, `current_stage` defaults via
  `effective_workflow.stages.find_by!(initial: true)`.
- The `compliance_strategy_step` select on the issue form now defaults to
  the next step (by `position`) after the document's furthest-completed
  milestone (found from its other `Issue`s' steps within the same
  `ComplianceStrategy`) - a prefilled convenience, not enforced. The field
  stays fully editable: skipping ahead or redoing an earlier milestone
  stays possible, because real projects need that exception sometimes (see
  the follow-up fix below for why this isn't locked, and why that's still
  auditable).
- Everything else (no hard auto-progression/order-enforcement, existing
  `NULL` rows left alone) is unchanged from the original plan.

## 4. Authorization

`app/policies/workflows/transition_policy.rb`:

```ruby
class Workflows::TransitionPolicy < ApplicationPolicy
  def perform?
    return false if user.nil?
    issuable, transition = record
    stage = transition.from_stage
    return false unless stage == issuable.current_stage
    discipline = stage.discipline || issuable.discipline
    user.has_role?(stage.required_role, discipline) ||
      user.is_admin? || user.is_app_owner?
  end
end
```

Two changes from what's already built: the class moves into the
`Workflows` namespace (correcting the naming deviation - see Context), and
the role/discipline come from `transition.from_stage` instead of from the
transition itself. Every transition out of a stage is now gated
identically, and a stage with its own `discipline` set checks against
that discipline rather than the issuable's.

Call sites become `authorize [@issue, @transition], :perform?,
policy_class: Workflows::TransitionPolicy`.

## 5. `IssuesController` / view

No structural change from what's already built - `perform_transition`,
the `@available_transitions` precompute, and the view partials all stay
as they are. The role/discipline resolution change is entirely internal to
the policy (section 4); nothing that calls it needs to change.

## 6. Admin configuration UI

Both clusters are global-catalog resources now, so both follow the same
pattern - `SourceFormatsController`/`SourceFormatPolicy` (standalone
controller, `required_role` of `:data_controller`, `edit?`/`update?`/
`destroy?` held tighter than `create?`):

- `Workflow`/`Workflows::Stage`/`Workflows::Transition` - standalone controller,
  nested nav (`Workflow` → its `Stage`s → each stage's `Transition`s). A
  stage's form now also picks `required_role` and an optional `discipline`
  (blank = "the issuable's own"). No graph-visualization builder -
  `Transition#from_stage_id`/`to_stage_id` stay two selects scoped to the
  workflow's own stages. A standard (project-less) `Workflow`'s `show` page
  gets one extra action: "Clone to project..." - picks a project, calls
  `#clone_for(project)`, redirects to the new project-owned copy for
  further editing.
- `ComplianceStrategy`/`ComplianceStrategies::Step` - also standalone/global
  now, same pattern as `Workflow` above (not `DisciplinesController`'s
  project-nested pattern, as originally planned). `edit?`/`update?` still
  gated by `locked_for_editing?`.

**Implemented.** `WorkflowsController`/`ComplianceStrategiesController`
(standalone, mirroring `SourceFormatsController`), with
`Workflows::StagesController`/`Workflows::TransitionsController`/
`ComplianceStrategies::StepsController` nested underneath (shallow
routes, matching this app's own convention and the Bullet Train
article's routing warning from earlier in this plan) and managed inline
on their parent's `show` page rather than getting their own index/show.
`WorkflowPolicy`/`ComplianceStrategyPolicy` are new; `Workflows::StagePolicy`/
`ComplianceStrategies::StepPolicy` are new, CRUD-only; `Workflows::TransitionPolicy`
gained CRUD methods (`new?`/`create?`/`edit?`/`update?`/`destroy?`)
alongside its pre-existing `perform?`, since Pundit resolves both to the
same class by convention and they're invoked through entirely different
call shapes (array vs. plain instance), so they don't collide. Both
`Workflow`/`ComplianceStrategy` gained `self.required_role` (`:data_controller`,
mirroring `SourceFormat.required_role`) and `self.navigator_order_sql`
(required by `Navigator`, missed in the original model-layer pass).

A few decisions made during the build that the plan text above didn't
anticipate:

- `clone_to_project` looks up its target `Project` with a plain
  `Project.find_by(id:)`, not `policy_scope(Project)` - the action is
  already gated by `WorkflowPolicy#clone_to_project?` (the same global
  trust tier as `create?`), and shouldn't be additionally restricted to
  only projects the current viewer personally holds a role on.
- `ComplianceStrategyPolicy#edit?`/`destroy?` depend on `record.locked_for_editing?`,
  which varies per row - unlike `SourceFormat`'s equivalent index view,
  where edit/destroy permission is invariant across the whole scope and
  gets computed once, `compliance_strategies/index`'s partial computes
  `policy(row).edit?`/`destroy?` per row.
- `Workflows::StagePolicy`/`Workflows::TransitionPolicy`/`ComplianceStrategies::StepPolicy`
  all needed a (no-op) `Scope` class even though none of them back an
  index action - `policy_scope` still requires one to resolve a single
  record by id in their controllers' `set_stage`/`set_transition`/`set_step`.
- Building a throwaway unsaved record to check `policy(...).new?` must
  use `Model.new(parent: @parent)`, never `@parent.children.build` - the
  latter both creates *and appends* to the already-loaded `children`
  association array, leaking the blank throwaway record into any later
  `@parent.children.each` in the same view (caught by a test:
  `compliance_strategies/show.html.erb` was doing exactly this and
  leaking a nil-`workflow` phantom step into its own steps table).

**Follow-up fix after building the admin UI**: `Workflow::Stage#discipline`
was built as `belongs_to :discipline, optional: true` - a real FK to one
specific project's `Discipline` row. That's wrong for the same reason
`ComplianceStrategy#project_id` was wrong (see Context) - a `Workflow`
isn't necessarily project-scoped, so pinning a stage to one specific
project's `Discipline` instance doesn't make sense for a standard/global
workflow that might apply to many projects, or none yet. The admin UI's
discipline selector was also offering real `Discipline` rows from every
project, which made no sense to present for a global workflow either.

Fixed the same way `Workflow#code`/`ComplianceStrategy#code` already
work: `Workflow::Stage` now has `discipline_code` (a plain string,
validated against `Discipline.standard_options.keys` - the same
registry `config/constants/discipline.yml` backs), not a `belongs_to`.
`#discipline_for(project)` resolves it to a real `Discipline` only once
a specific project is known (`project.disciplines.find_by(code:
discipline_code)`), returning `nil` if the project excluded that
standard discipline at creation - callers (`Workflows::TransitionPolicy#perform?`)
fall back to the issuable's own discipline in that case, same as a blank
`discipline_code`. The admin form's selector now offers the standard
discipline codes with translated names
(`Discipline.standard_options.map { |code, attrs| [t("discipline.name.#{code}",
default: attrs[:name]), code.to_s] }`), mirroring the exact pattern
`disciplines/_form.html.erb`'s own `copy_from_standard` selector already
uses. `Workflow#clone_for` copies `discipline_code` as a plain string
field - no lookup needed, simpler than the FK version it replaced.

**Follow-up fix: cloning was "shading" unrelated steps - and the first
repair attempt still did.** `#clone_for(project)` originally gave the clone
the *same* `code` as the original, and
`ComplianceStrategies::Step#workflow_for(project)` resolved by matching
that `code` (`Workflow.find_by(code: workflow.code, project:)`). `code`
identifies a *kind* of
workflow, not a specific use of one - so any number of unrelated
`ComplianceStrategies::Step`s, across different `ComplianceStrategy`s and
`DocType`s, can point at the same standard `Workflow` row. Cloning that
workflow for one project to satisfy *one* step's bespoke requirement
silently became the resolved workflow for *every* step sharing that code
in that project, including ones perfectly well served by the generic
graph.

The first repair attempt kept the resolution point upstream, in the
catalog chain, just made it explicit instead of code-matched: a
many-to-many `Workflows::StepOverride` join between a project-owned
`Workflow` and the `ComplianceStrategies::Step`(s) it overrides. That
narrowed the blast radius from "the whole project" to "any step sharing
this join row" - but `DocType belongs_to :compliance_strategy`, and more
than one `DocType` in the *same* project can easily share the same
`ComplianceStrategy`, hence the same `Step`. An override meant for one
`DocType`'s bespoke need would still silently apply to every other
`DocType` sharing that step in the same project. Still shading, just one
level further down.

The actual fault was trying to anchor the override on something *shared*
at all - the `Step`, the `DocType`, even the `Project` - when the real axis
of variation is per-document, sometimes per-issue: a cross-discipline
interface review needing non-standard sign-off is a property of *that
specific document's situation*, not of its `doc_type` or its project as a
whole. The fix: the override lives directly on `Issue` - a private,
per-document, per-milestone instance that nothing else ever resolves
through. Nothing shared, so nothing to shade.

- `Issue` gains `belongs_to :workflow, optional: true` (section 3). `nil`
  (the default, true for nearly every issue) means "use
  `compliance_strategy_step.workflow`, the global standard for this
  milestone." Set means "use this specific project-owned workflow
  instead," scoped to exactly this one issue.
- The `Workflows::StepOverride` join model from the first repair attempt
  is dropped entirely - no longer needed. `ComplianceStrategies::Step`
  reverts to a plain `belongs_to :workflow`, with no `#workflow_for`
  method at all; project-override resolution is entirely `Issue`'s own
  concern now (`#effective_workflow`, section 3).
- Only `:data_controller` or `:project_admin` (or a global admin) may set
  or change this override - it's not exposed to an ordinary `:designer`
  creating a routine issue, who just gets whatever the chain resolves to.
  This needs its own policy check, distinct from ordinary issue
  create/edit permission, and its own line in `docs/ROLES_AND_PERMISSIONS.md`'s
  Issue section once this is built (not done yet - protected doc, needs
  the developer's explicit go-ahead per CLAUDE.md).
- The override is locked once the issue has actually started progressing
  - i.e. once `transition_events.exists?` - since `current_stage` may not
    exist at all in a different graph once stages have been visited.
    Mirrors this app's existing "cannot change X association once set"
    pattern (see `tagable_type.taken`/`change_tagable` in the locale
    files for the precedent), enforced the same way: a model validation
    blocking the change, not just a UI affordance that disappears.
- The picker lists **every** workflow the project owns - deliberately not
  filtered out, for flexibility on a big project where you can't predict
  every real need in advance - but **sorted** so the most relevant
  candidates surface first: workflows whose `cloned_from` points at this
  step's own standard workflow float to the top, everything else stays
  present further down rather than hidden.
- The primary place to *trigger* a clone moves to the issue form itself,
  next to this picker (a "none of these fit - clone the standard one now"
  action) - that's when the need actually becomes visible, not while
  browsing the abstract workflow catalog. Actually building out the
  clone's stages/transitions is real graph-editing work that doesn't
  belong inside an issue form, so the flow is: trigger from the issue
  screen → hand off to the existing `Workflow`/`Workflows::Stage`/
  `Workflows::Transition` admin screens to build it out → return to the
  issue and select it. The existing "Clone to project..." trigger on the
  global `Workflow`'s own `show` page stays too, as a secondary entry
  point for a data_controller doing proactive catalog prep ahead of a
  known need, without having to open a specific issue first.
- `Workflow#cloned_from` (self-referential lineage) and `variant_reason`
  (required free-text, "why does this variant exist") from the first
  repair attempt are both still worth keeping - they're catalog hygiene,
  independent of where the override itself lives. `#clone_for(project)`
  still deep-copies stages/transitions and sets `cloned_from: self`;
  `code` is still the clone's own, project-unique, purely-cosmetic label
  (default suggested as `"#{code}_variant_#{n}"`, editable). What's
  dropped is only the StepOverride multi-select that used to accompany
  cloning - a clone no longer declares upfront which step(s) it's "for";
  it's just added to the project's catalog, and gets attached to whichever
  issue(s) actually pick it, whenever that happens.
- **On the auditor question** (raised when deciding not to lock the
  milestone-step default, section 3): not locking which milestone comes
  next doesn't leave a gap, because this app already has three
  independent layers that make an out-of-sequence or overridden choice
  legible after the fact without any new field: `Issue#reason` (already
  required on every issue, and the natural place to record *why* this one
  departed from the expected next step or used a non-standard workflow),
  `Workflows::TransitionEvent`'s full history (who, when, optional
  comment, per transition actually fired), and PaperTrail's version
  history on every record. Between those three, an auditor can always
  reconstruct *what* happened and *why* it was recorded, even though the
  system itself doesn't force sequence - consistent with how this plan
  treats rigor throughout (stage-level role checks, not a hard state
  machine).
- Migration consequences: `issues` gains `workflow_id` (nullable FK);
  `workflows` gains `cloned_from_id` (nullable, self-referential FK) and
  `variant_reason` (string, nullable at the DB level, required by the
  model only when `project_id` is present). No `workflow_step_overrides`
  table is needed after all. No existing data needs backfilling - no
  project-owned `Workflow` has been created outside of admin-UI dev
  testing, which was already cleaned up (see the dev-database cleanup
  earlier in this project's history).

## 7. i18n

Same shape as already built, with `required_role`/`discipline` attribute
labels moved from `workflows/transition` to `workflows/stage` in all 4
locales (English placeholder where a real translation isn't available,
per the project's established i18n-parity rule - every locale needs every
key). Per CLAUDE.md, test the translated string, not the key.

## 8. Tests (Minitest/FactoryBot, one file at a time per CLAUDE.md)

- Factories: `workflow_stage` gains `required_role`/`discipline` traits;
  `workflow_transition`'s factory drops `required_role`.
- Model tests: `Workflows::Stage` - `required_role` inclusion validation
  (moved); `Workflows::Transition` - no longer validates `required_role`
  (removed). `Workflows::TransitionEvent` tests unchanged.
- New: `Workflow#clone_for` test - clones stages and transitions into a
  new project-owned workflow with the same `code`; editing the clone's
  stages/transitions afterward doesn't affect the original.
- New: `ComplianceStrategies::Step#workflow_for` test - returns a project's
  own matching-`code` workflow when one exists, else the global one.
- `Workflows::TransitionPolicy` test: an accredited `checker` can fire
  *either* transition out of a `checker`-required stage (this is the
  behavior the redesign is for - it couldn't be true before, when each
  transition could name a different role); a `designer` cannot; a
  `checker` still can't fire it from the wrong current stage; a stage with
  a `discipline` set checks that discipline's role-holders, not the
  issuable's own.
- `issues_controller_test.rb`: unchanged expectations (`perform_transition`
  success/wrong-role/wrong-stage/missing-comment paths) - the underlying
  authorization now reads from the stage, but the observable behavior for
  a workflow where every transition out of a stage already shared a role
  (true of the seeded "Simple Review" workflow) doesn't change.

## Known limitations (document, don't solve now)

- Parallel/multi-actor review - deferred, same as the original plan's
  single-actor-v1 decision, but now with a concrete motivating case:
  interface documents that genuinely need sign-off from more than one
  discipline *at once* (not in sequence) - e.g. an electrical/instrumentation
  boundary document needing both disciplines' approval before anyone can
  move it forward. This is a real, recurring need in EPC engineering, and
  likely in other fields with cross-discipline deliverables. v1's
  sequential chaining (stage A, requiring discipline X's role; stage B,
  requiring discipline Y's role; one after the other) covers "needs
  exactly these N disciplines, not all of them" *in sequence*, which goes
  a long way - but true parallel sign-off (order doesn't matter, nothing
  proceeds until every required party has signed off) isn't covered and
  will need a revisit. The shape discussed earlier for quorum/multi-actor
  transitions (role slots on a stage or transition, one row per actor's
  sign-off, firing a single event once every slot is filled) is still the
  likely direction - this note just confirms it's a real near-term need,
  not a hypothetical one.
- v1's stage-level role check authorizes *anyone* holding the required
  role (scoped to the resolved discipline), not one specific assigned
  individual - there's no "claim" step recording who, specifically, took
  responsibility for this stage. Formal per-instance assignment (BPM-style
  claim/complete) is a further refinement beyond this revision, not
  required to fix the "different transitions, different deciders"
  inconsistency this revision does fix.
- `ChangeManagement::Request` is not wired to this engine yet - the models
  in sections 1-2 are already polymorphic/workflow-agnostic, so that's a
  follow-up pass (give `Request` the same `current_stage`/`transition_events`
  treatment `Issue` gets here), not a rework.
- Export/snapshot "freeze a document artifact" work (separately discussed,
  not part of this plan) doesn't yet have anywhere to attach its content -
  `Document` has no storage field at all yet. The one thing worth keeping
  in mind when that work starts: it should most likely attach its content
  to `Issue` (the per-milestone, per-workflow-run unit this plan
  establishes), not to `Document` directly, so it lines up with what this
  plan builds rather than needing rework.
- Existing `Issue` rows have no `current_stage`/`compliance_strategy_step`
  and are left `NULL`, not backfilled - no transition UI renders for them.
- A project might one day want to declare a preference for a whole
  *family* of standard strategies - e.g. "this project follows ISO 19650
  strategies" vs. "this project follows EPC strategies" - rather than
  picking individual strategies one at a time. That implies tagging each
  seeded strategy with a `family`/`standard` category (`iso_19650`, `epc`,
  ... - both now real, seeded strategies, see section 2) and letting a
  project record a preferred one,
  used to default or filter which strategies get suggested for its
  `DocType`s - still just metadata and a filter, not a new ownership
  relationship or a per-project copy. Raised in discussion, explicitly
  deferred as a future embellishment; not needed for `DocType` to simply
  reference one strategy directly, as this plan does.
- This revision changes already-migrated schema (`required_role` moves
  from `workflow_transitions` to `workflow_stages`; `compliance_strategies.
  project_id` is dropped entirely and its `code` uniqueness scope
  changes). Since
  commit `7432203` already ran its migrations, applying this revision
  means new migrations that alter/reverse parts of what's already there,
  plus a data migration to consolidate any per-project `ComplianceStrategy`
  rows `Project#after_create` already created back down to the one shared
  global row (reparenting the `DocType`s that reference them) before
  dropping the per-project copies - not just a fresh `rails generate
  migration`. Low-risk while this is still early/pre-production data, but
  worth the developer's attention before running it.

## Verification

1. `bin/rails db:migrate` (developer runs this; not run by the assistant).
1. Run each new/changed test file individually, never combined, per
   CLAUDE.md: the model tests, the policy test, `issues_controller_test.rb`,
   and the new `Workflow#clone_for`/`ComplianceStrategyStep#workflow_for`
   tests.
1. Manual check: as a user with `designer` on a discipline, create an
   issue picking the seeded "Simple Review" milestone, confirm it starts
   at "Draft" with a "Draft→Checking" button and no others; as `checker`,
   confirm "Checking→Approved" and "Checking→Draft" both appear and fire
   correctly, including the comment requirement on reject; confirm
   transition history shows both events with the right user/date/comment.
1. Manual check: clone the "Simple Review" workflow into a test project,
   add a discipline-pinned stage, confirm a user holding the right role
   *for that pinned discipline* can fire its transition even when it
   differs from the issue's own discipline, and that a user holding the
   same role for the issue's own (different) discipline cannot.
