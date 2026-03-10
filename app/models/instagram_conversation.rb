class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  belongs_to :instagram_contact
  has_many :instagram_messages, dependent: :destroy

  validates :instagram_contact_id, uniqueness: true

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :active, -> { joins(:status).where(statuses: { slug: "active" }) }

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  private

  def default_status_slug_for_statusable
    "active"
  end

  def default_disposition_slug_for_statusable(_status)
    "general"
  end

  def status_catalog_owner_for_statusable
    Status.catalog_for_model(self.class.base_class.name)
  end

  def ensure_status_catalog_for_statusable!(owner)
    Status.ensure_conversation_defaults_for!(owner: owner)
  end
end
