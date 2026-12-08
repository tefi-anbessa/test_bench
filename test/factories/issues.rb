FactoryBot.define do
  factory :issue do
    # Attributes
    association :document
    revision_code { generate_next_code_for_document(document) }
    reason { "Issued for Design" }
    # A self-contained milestone/workflow (see the compliance_strategy_step
    # factory) - not tied to the document's own doc_type/compliance
    # strategy, since nothing validates that cross-link.
    association :compliance_strategy_step
    # Handle source_format - use provided one or leave nil
    after(:build) do |issue, evaluator|
      if evaluator.source_format
        issue.source_format = evaluator.source_format
      end
      # Don't create anything if not provided - leave as nil
    end
  end
end

def generate_next_code_for_document(document)
  return "A" unless document

  # Find all existing codes for this document
  existing_codes = Issue.where(document_id: document.id)
                                        .pluck(:revision_code)
                                        .sort

  # Find the next available code
  last_code = existing_codes.last
  last_code ? last_code.succ : "A"
end
