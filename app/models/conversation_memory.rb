class ConversationMemory < ApplicationRecord
  belongs_to :instagram_conversation

  validates :intent_score, numericality: { only_integer: true }
  validates :wants_human, inclusion: { in: [true, false] }

  def merge_extracted_facts!(new_facts)
    merged = (extracted_facts || {}).merge(new_facts.compact_blank)
    update!(extracted_facts: merged)
  end
end
