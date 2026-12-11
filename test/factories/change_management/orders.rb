FactoryBot.define do
  factory :change_management_order, class: ChangeManagement::Order do
    # Associations
    association :proposal, factory: :change_management_proposal
    # project is set automatically at build time in the real app - the
    # factory mirrors that by deriving it from proposal (see
    # Order#proposal_belongs_to_own_project).
    project { proposal.project }
    # Self-contained by default - see the proposal factory's own comment.
    workflow do
      wf = create(:workflow)
      create(:workflow_stage, workflow: wf, initial: true)
      wf
    end

    # Attributes
    description { Faker::Lorem.paragraph(sentence_count: 2) }

    # Same reconciliation idiom as the proposal factory's own - see its
    # comment.
    after(:build) do |order|
      if order.proposal.project != order.project
        request = create(:change_management_request, project: order.project)
        order.proposal = create(:change_management_proposal, request: request)
      end
    end
  end
end
