FactoryBot.define do
  factory :change_management_proposal, class: ChangeManagement::Proposal do
    # Associations
    # strategy: :create, always - a plain build() of this factory must
    # still force the request's own project to be really persisted, so
    # its after_create :create_disciplines callback actually runs (the
    # discipline attribute below depends on that) - mirrors the
    # electrical_cable_type factory's own create(:project) idiom for the
    # same reason.
    association :request, factory: :change_management_request, strategy: :create
    # project is set automatically at build time in the real app
    # (NestedResourcesController builds via
    # current_project.change_management_proposals.build) - the factory
    # mirrors that by deriving it from request, rather than an
    # independent association, so it's never accidentally mismatched
    # (see Proposal#request_belongs_to_own_project).
    project { request.project }
    discipline { project.disciplines.first }
    # Self-contained by default - its own workflow with an initial
    # stage, same idiom as the compliance_strategy_step factory, so
    # WorkflowProgressable#set_initial_stage always has somewhere to go
    # without every caller having to wire one up by hand.
    workflow do
      wf = create(:workflow)
      create(:workflow_stage, workflow: wf, initial: true)
      wf
    end

    # Attributes
    description { Faker::Lorem.paragraph(sentence_count: 2) }
    cost_benefit_analysis { Faker::Lorem.paragraph(sentence_count: 2) }
    risk_assessment { Faker::Lorem.paragraph(sentence_count: 2) }
    engineering_design { Faker::Lorem.paragraph(sentence_count: 2) }

    # A caller that overrides `project` directly without also overriding
    # `request` (e.g. the generic setup_project_resources test helper,
    # which only ever knows to pass `project:`) would otherwise get a
    # request belonging to some other, unrelated factory-built project -
    # rebuild request to match instead, same "whichever one is
    # explicitly given drives the other" idiom as the :tag factory's own
    # project/discipline handling. A test that deliberately wants a
    # mismatched request (e.g. "rejects a request belonging to a
    # different project") builds normally through this reconciliation,
    # then reassigns request afterward on the still-unsaved object.
    after(:build) do |proposal|
      if proposal.request.project != proposal.project
        proposal.request = create(:change_management_request, project: proposal.project)
      end
    end
  end
end
