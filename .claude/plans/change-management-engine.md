# Change Management: Proposal, Order, and the Issue link (issue #8)

## Context

GitHub issue #8 ("Change management") asks to build out Management of
Change with its remaining models: proposal, order, and "workflows". This
plan is the product of an extended design discussion on this branch,
grounded in `docs/ROLES_AND_PERMISSIONS.md`'s existing "Permissions for
Change Management Models" section and the existing
`ChangeManagement::Request` model/policy/controller (already built and
correct). Key decisions:

- **Reuse the real Workflow engine - directly, not through
  ComplianceStrategy.** `ComplianceStrategy`/`Step` exist to solve "a
  `Document` accumulates many `Issue`s over its life, and different
  milestones of that life may need different approval rigor" - that's
  why `DocType -> ComplianceStrategy -> Step -> Workflow` has that extra
  layer. A `Proposal` or `Order` is a single bounded thing with one
  lifecycle, not a document accumulating revisions, so that layer isn't
  pulling its weight here. Decided: `Proposal` and `Order` each get a
  **direct, required `belongs_to :workflow`** (not an override of a
  derived default, since there's nothing to derive it from) plus
  `current_stage`/`transition_events`, reusing `Workflow`,
  `Workflows::Stage`, `Workflows::Transition`, and
  `Workflows::TransitionEvent` (its `issuable` is already polymorphic)
  exactly as they stand. This also means project admins can **clone and
  customize** the CP/CO approval chain per project via the existing
  `clone_to_project` mechanism, with zero new code - that's the real
  payoff of reusing the engine rather than a bespoke status enum.
- **Don't refactor `Issue` to share a concern with Proposal/Order.**
  `Issue`'s own workflow-progression code (`current_stage`, `workflow`
  override, `effective_workflow`, `set_initial_stage`,
  `workflow_belongs_to_own_project`, `workflow_immutable_once_started`)
  is entangled with its milestone-derived-default/override semantics,
  which genuinely differs from Proposal/Order's "workflow is just
  required, directly" semantics - forcing both into one shared concern
  would mean either compromising Issue's existing behavior or building
  an abstraction that doesn't actually fit either side cleanly. Instead:
  a **new, small shared concern** (`WorkflowProgressable`, see below)
  used only by `Proposal` and `Order` - genuinely identical between
  those two, and zero risk to Issue/Document's existing working code.
  (Unifying all three later, if it ever earns its keep, is a separate
  follow-up - not attempted now.)
- **View reuse is partial, and that's fine.** `shared/_transition_history.html.erb`
  (the past-events list) is already generic - it only branches on
  `event.data_snapshot`, which will simply be absent for Proposal/Order's
  events - so it's reused as-is. `shared/_transitions.html.erb` (the
  *firing* form) is not reusable as-is - it calls
  `issuable.document.doc_type.storage_type_file?` directly, which would
  raise on a Proposal/Order. Proposal/Order get their own small
  transitions-firing partial (just a comment field + submit buttons, no
  file-upload branch - they have no file/data-snapshot concept at all).
- **Issue links only to Order, never to Proposal.** A Proposal is pure
  deliberation (options/cost/risk/design) - at that point no concrete
  document revision exists yet to link to. An Order is the actual
  authorization. `Issue` gets one new optional `belongs_to :change_order`.
  An `Issue` with no `change_order` is an informal correction (shared
  via the normal revision/transition history already, no extra gate);
  one that cites a `change_order` is a formal, authorized change.
- **"Parallel changes affecting the same document" stays sequential.**
  Real merge scenarios exist in practice but are explicitly accepted as
  out of scope - each revision is still authorized by at most one Order,
  and `Order has_many :issues` already lets one CO span multiple
  documents/disciplines.
- **Content: plain text fields + attachments + a real affected-documents
  list, not rich text.** Every long-text field in this app
  (`Request#reason`/`summary`, every model's `notes`) is a plain `text`
  column rendered via `simple_format` - rich text (ActionText/Trix) would
  be a first for this codebase and isn't justified here. Attachments use
  `has_many_attached` (a first too - every existing attachment is
  `has_one_attached` - but a small, standard ActiveStorage feature). The
  affected-documents list is a real many-to-many join table, not free
  text, because it's the kind of thing worth querying later (e.g. "show
  pending changes affecting this document" on `Document#show`) - the
  first genuine M:N join table in this codebase (confirmed by
  exploration: every existing `through:` association here rides a plain
  hierarchical FK chain, not a dedicated join model), so built by hand,
  small and simple.
- **RBAC matrix had two bugs, already fixed in
  `docs/ROLES_AND_PERMISSIONS.md`** (done, not part of this
  implementation): "Create Proposal/Order" no longer grants the
  designer-level Accredited User (only PM/Admin may initiate); "Edit
  Proposal" no longer grants Team Member (only PM/Admin/Accredited may
  edit, matching Edit Order). The doc now also states the lead-discipline
  decision below.
- **Lead discipline:** `Proposal` gets a real `belongs_to :discipline`
  (the discipline assigned to develop it). `Order` does **not** get its
  own independent discipline field - it delegates to its originating
  Proposal's.

Two **pre-existing bugs found incidentally**, not part of the issue but
worth fixing alongside it since the same files are touched anyway:
1. `ChangeManagement::Base#required_role` is a dead `[TODO: set roles
   after revamp of RBAC system]` stub - `ProjectResourcePolicy` (which
   `Request`/`Proposal`/`Order` all use) never calls `required_role` at
   all; every action is gated through each policy's own
   `user_is_accredited?`. Delete it (not yet done).
1. **(Done)** The non-English change-management locale files (`km`/`cn`/`th`)
   used top-level key `project_change:` under `activerecord.models`/
   `activerecord.attributes`, while English correctly uses
   `change_management/request:` (matching `ChangeManagement::Request`'s
   real Rails i18n key). **Every non-English translation for the entire
   ChangeManagement module is currently dead.** Confirmed via
   `config/locales/change_management/{km,cn,th}/*.yml` vs
   `config/locales/change_management/en/*.yml`. Fix this key rename
   first (preserving the already-translated values) before adding new
   Proposal/Order entries to the same files.

## 1. Seed the two Workflows this feature needs

**Not a migration** - `db/seeds/compliance_strategies.rb` is this app's
current, authoritative convention for this kind of catalog data (a
migration was only ever used for the one historical "Simple Review"
workflow, superseded by the seeds file going forward - see that file's
own header comment). Added `db/seeds/change_management.rb`, required
from `db/seeds.rb` right after `compliance_strategies` (so its
`seed_workflow` helper is already defined), reusing that exact helper -
no ComplianceStrategy involved, direct `Workflow`/`Stage`/`Transition`
rows only:

**"Change Proposal Review"** (code `change_proposal_review`) - stages
`submitted` (initial) -> `approved` (terminal) / `needs_revision`
(-> `resubmit` back to `submitted`) / `rejected` (terminal). No
"draft"/"submit" stage - only PM/Admin may create a Proposal at all, so
creation itself already represents entering the workflow at its first
real stage.

**"Change Order Implementation"** (code `change_order_implementation`) -
stages `raised` (initial) -> `in_progress` -> `completed` (terminal),
plus `cancelled` (terminal, reachable from `raised` or `in_progress`).

`required_role` is `approver` on `submitted` (all three review
decisions), `designer` on `needs_revision`/`raised`/`in_progress` (plain
forward progress, including resubmitting and cancelling) - always a
lead-discipline role, checked against the issuable's own `discipline`
(`Workflows::Stage#discipline_code` left blank, so
`Workflows::TransitionPolicy#perform?` falls back to
`issuable.discipline`) - never `project_manager`, which wouldn't be
checkable this way at all (it's a project-scoped role, not a discipline
one). Stage/transition `code:` values reuse existing translation keys
where the concept already recurs (`approved`/`approve`/`reject` are
shared with the pre-existing workflows in
`config/locales/core/*/​*.workflow.yml`); new codes
(`submitted`/`needs_revision`/`rejected`/`resubmit`/`request_revision`/
`raised`/`in_progress`/`completed`/`cancelled`/`begin_implementation`/
`complete`/`cancel`, plus the two workflow-level codes) were added to
all four locales' `*.workflow.yml` alongside it.

Being ordinary `Workflow` rows, every project can later clone either one
(`clone_to_project`) and edit its own copy's stages/transitions, exactly
as already supported for Document workflows - no new code required for
that.

## 2. `WorkflowProgressable` concern (new, shared only by Proposal/Order)

`app/models/concerns/workflow_progressable.rb`:

```ruby
module WorkflowProgressable
  extend ActiveSupport::Concern

  included do
    belongs_to :workflow
    belongs_to :current_stage, class_name: "Workflows::Stage", optional: true
    has_many :transition_events, as: :issuable, class_name: "Workflows::TransitionEvent"

    validate :workflow_belongs_to_own_project
    before_validation :set_initial_stage
  end

  private

    def set_initial_stage
      return if current_stage.present? || workflow.blank?
      self.current_stage = workflow.stages.find_by(initial: true)
    end

    def workflow_belongs_to_own_project
      return if workflow.blank?
      errors.add(:workflow, :wrong_project) if workflow.project.present? && workflow.project != project
    end
end
```

(Mirrors `Issue`'s own `set_initial_stage`/`workflow_belongs_to_own_project`
shape as a *pattern*, not a literal shared method - Issue keeps its own,
since its semantics differ as explained above.)

`Proposal`/`Order` each `include WorkflowProgressable`.

## 3. Generator baseline for Proposal and Order

Use the project's own scaffold generator (`--nesting=project`) - confirmed
this is exactly how `Request` itself was originally produced (then
hand-extended for serial numbering/`Versionable`/paper trail, none of
which Proposal/Order need). Read `docs/GENERATORS.md` and the scaffold
generator's own usage output before invoking it for exact field-type flag
syntax.

**`ChangeManagement::Proposal`**
- `belongs_to :request, class_name: "ChangeManagement::Request"` -
  immutable after creation (`attr_readonly`), the originating CR.
- `belongs_to :discipline` - the lead discipline, required.
- `include WorkflowProgressable` (adds `workflow`/`current_stage`/`transition_events`).
- `description`, `cost_benefit_analysis`, `risk_assessment`,
  `engineering_design` - plain `text` columns (DEVELOPER_NOTES' own
  description of what a CP contains, split into its distinct concerns).
- `has_many_attached :files`.

**`ChangeManagement::Order`**
- `belongs_to :proposal, class_name: "ChangeManagement::Proposal"` -
  immutable after creation, the approved proposal it authorizes.
- `include WorkflowProgressable`.
- `description` - plain `text` (the authorized scope/instructions).
- `has_many_attached :files`.

**Revised from the original plan** (caught while actually building it,
not just a style choice): the original intent was for neither model to
have an independently-settable `project_id` column, deriving `#project`
from `#request`/`#proposal` instead - same precedent as
`Document#discipline`/`#project`. That broke in practice:
`NestedResourcesController#new_resource`/`#create_resource` builds every
`:project`-nested resource via `@parent.change_management_proposals.build()`,
which needs a real `project_id` column for Rails' `has_many`/`belongs_to`
machinery to set automatically, and `ProjectResourcePolicy::Scope` hard-codes
`where(project_id: ...)`. So `project_id` stays a real, generator-standard
column on both after all - but with no actual drift risk, since it's set
once, automatically, at build time (before the user even picks a
request/proposal - the request/proposal dropdown is itself already
`policy_scope`-restricted to the current project), and `attr_readonly`
afterward. `Proposal#request_belongs_to_own_project`/
`Order#proposal_belongs_to_own_project` add a defensive check against
direct param tampering anyway (same idiom as `Cable`'s
`discipline_mismatch`). `discipline` is unaffected by any of this - it's
real only on `Proposal`; `Order` still delegates it (and `request`)
through `proposal`, since nothing in the generic `:project`-nesting
machinery touches `discipline` at all.

Add a DB unique index enforcing the 1:1s: `change_management_proposals.request_id`
unique, `change_management_orders.proposal_id` unique. Add
`has_one :proposal` on `Request`, `has_one :order` on `Proposal`.

## 4. Transition-firing: controller + view

New shared controller concern, used only by the two new controllers (not
`IssuesController` - zero risk to existing behavior):
`app/controllers/concerns/workflow_transition_actions.rb`, providing a
`perform_transition` action shaped like `IssuesController#perform_transition`
(transaction-wrapped: build `Workflows::TransitionEvent`, update
`current_stage`, authorize via `Workflows::TransitionPolicy`) but without
any of Issue's file/data-snapshot branching - there is none here.

New partial `change_management/shared/_transitions.html.erb` (comment
field + submit buttons only, no file-upload branch) for firing a
transition - `shared/_transitions.html.erb` is not reusable as-is (see
Context). `shared/_transition_history.html.erb` **is** reused as-is on
both `Proposal#show` and `Order#show`.

## 5. Affected-documents join (hand-built, no generator)

Two small join models, each with just two FKs + timestamps - no extra
columns, no per-row notes field:

- `ChangeManagement::ProposalDocument` (table
  `change_management_proposal_documents`: `proposal_id`, `document_id`).
  `Proposal has_many :proposal_documents, dependent: :destroy,
  has_many :documents, through: :proposal_documents`.
- `ChangeManagement::OrderDocument` (table
  `change_management_order_documents`: `order_id`, `document_id`). Same
  shape on `Order`.

No separate controller/policy/routes for either join model - same
precedent as `DataSnapshotSource` (no controller/policy/views of its
own). Managed from within the Proposal/Order form as a multi-select of
the current project's documents (`policy_scope(Document)`).

On `Order` creation, default its `documents` to a copy of its originating
`Proposal`'s `documents` (one-time copy, not a live link) -
independently editable afterward, since the authorized scope can end up
narrower or wider than what was proposed.

## 6. Issue -> Order link

In `app/models/issue.rb`, directly after the existing `workflow`
association:

```ruby
# The Change Order that authorized this revision, if any - absent for an
# informal correction, shared through the normal revision history with
# no extra gate (see docs/ROLES_AND_PERMISSIONS.md's Change Management
# section). Never a Proposal - at proposal time no concrete revision
# exists yet to link to.
belongs_to :change_order, class_name: "ChangeManagement::Order", optional: true
```

Add `:change_order_id` to both `create_params` and `resource_params` in
`IssuesController` (plain explicit `.permit(...)` lists today - a
one-line addition each). Add `:change_order` to
`Issue.ransackable_associations`.

Migration: `add_reference :issues, :change_order, foreign_key: { to_table:
:change_management_orders }`.

View: a select for `change_order_id` scoped to the current project's
Orders, added wherever `source_format`/other optional references are set
on the Issue form - same `options_from_collection_for_select` +
`form_field(..., type: :select, collection: ...)` pattern already used
for `Tag#location_id`.

## 7. Policies

`ChangeManagement::ProposalPolicy` and `OrderPolicy` both inherit
`ProjectResourcePolicy`, same as `RequestPolicy`. Unlike `Request`
(identical create/edit accreditation), these need **different**
accreditation for create vs. edit, so they override `new?`/`create?`
directly:

```ruby
# Only PM/Admin may initiate - never the lead discipline's own designer.
def new?
  user_can_initiate? && record.project == current_project
end
def create?
  current_project.present? && user_can_initiate? && record.project == current_project
end

private

def user_can_initiate?
  return false if user.nil?
  user.has_role?(:project_manager, record.project) || user.is_admin? || user.is_app_owner?
end

# Edit (inherited edit?/update? from ProjectResourcePolicy already call this).
def user_is_accredited?(record)
  return false if user.nil?
  user.has_role?(:project_manager, record.project) ||
    user.has_role?(:designer, record.discipline) ||
    user.is_admin? || user.is_app_owner?
end
```

`OrderPolicy` is the same shape, `record.discipline` resolving through
`Order#discipline`'s delegation to its proposal. Both inherit `destroy?`
unmodified from `ProjectResourcePolicy` (admin or project-admin only) -
same as `Request`. Firing a workflow transition is authorized separately
via `Workflows::TransitionPolicy`/`stage.required_role` (see Section 1) -
independent of `edit?`, same separation already established for `Issue`.

## 8. i18n

Fix the `project_change` -> `change_management/request` key rename in
the three non-English locale files first (see Context). Then add
`change_management/proposal` and `change_management/order` entries to
all four locales' `*.models.yml`/`*.views.yml`, following
`change_management/request`'s existing shape.

## 9. Tests

Generator-produced model/controller/policy/system tests for Proposal and
Order, extended by hand for:
- The create-vs-edit accreditation split (PM can create, lead-discipline
  designer cannot; lead-discipline designer can edit once it exists).
- `WorkflowProgressable`: initial stage set from the workflow, wrong-project
  workflow rejected, transition firing advances `current_stage` and
  records a `Workflows::TransitionEvent`.
- `Order` defaulting its `documents` from its `Proposal`'s at creation,
  then independently editable afterward.
- `Issue#change_order` - optional, accepts any Order,
  `ransackable_associations` updated.
- The 1:1 uniqueness (`Request` can't get a second `Proposal`, `Proposal`
  can't get a second `Order`).

## Verification

1. Ask the developer to run the new migrations (`bin/rails db:migrate`)
   and the catalog seed (`bin/rails db:seed`) and paste back the output -
   not run directly.
1. `bin/rails test test/models/change_management/proposal_test.rb`
1. `bin/rails test test/models/change_management/order_test.rb`
1. `bin/rails test test/policies/change_management/proposal_policy_test.rb`
1. `bin/rails test test/policies/change_management/order_policy_test.rb`
1. `bin/rails test test/models/issue_test.rb`
1. `bin/rails test test/controllers/change_management/proposals_controller_test.rb`
1. `bin/rails test test/controllers/change_management/orders_controller_test.rb`
1. `bin/rails test test/system/change_management/proposals_system_test.rb`
1. `bin/rails test test/system/change_management/orders_system_test.rb`
(each its own invocation, per CLAUDE.md - never combined)

## Explicitly out of scope

The `ComplianceStrategy`/`Step` layer for CP/CO (direct `Workflow`
instead); refactoring `Issue` onto `WorkflowProgressable`; Issue linking
to Proposal; true parallel/concurrent change merging; per-affected-document
notes on the join tables; rich text; DataSnapshot-style content capture
for Proposal/Order (nothing document-like to snapshot).
