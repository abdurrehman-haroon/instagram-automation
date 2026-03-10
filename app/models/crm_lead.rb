class CrmLead < ApplicationRecord
  belongs_to :instagram_conversation

  validates :lead_temperature, presence: true
  validates :status, presence: true
  validates :intent_score, numericality: { only_integer: true }
end
