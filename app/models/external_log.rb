# Raw data kept for a record, such as Meta's payload ("payload") or what the AI returned ("llm").
class ExternalLog < ApplicationRecord
  belongs_to :loggable, polymorphic: true

  validates :kind, presence: true, uniqueness: { scope: %i[loggable_type loggable_id] }
end
