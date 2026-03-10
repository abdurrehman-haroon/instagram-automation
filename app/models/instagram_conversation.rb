class InstagramConversation < ApplicationRecord
  belongs_to :instagram_account
  belongs_to :instagram_contact
  has_many :instagram_messages, dependent: :destroy
  has_one :conversation_memory, dependent: :destroy
  has_one :crm_lead, dependent: :destroy

  validates :instagram_contact_id, uniqueness: { scope: :instagram_account_id }
  validates :status, presence: true
  validates :lead_stage, presence: true

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :active, -> { where(status: "active") }
  scope :escalated, -> { where(status: "escalated") }

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  def escalated?
    status == "escalated"
  end
end
