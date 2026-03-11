class InstagramConversation < ApplicationRecord
  include ActsAsStatusable
  include HasExternalLogPayload

  belongs_to :instagram_contact
  has_many :instagram_messages, dependent: :destroy

  validates :instagram_contact_id, uniqueness: true

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :active, -> { joins(:status).where(statuses: { slug: "active" }) }

  before_validation :assign_default_status_and_disposition, on: :create

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  private

  def assign_default_status_and_disposition
    return if status.present?

    default_status = self.class.statuses.find_by(slug: "active")
    return unless default_status

    self.status = default_status
    self.disposition = default_status.dispositions.active.find_by(slug: "general") if default_status.requires_disposition?
  end

end
