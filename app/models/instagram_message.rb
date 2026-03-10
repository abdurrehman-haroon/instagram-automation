class InstagramMessage < ApplicationRecord
  belongs_to :instagram_account
  belongs_to :instagram_contact
  belongs_to :instagram_conversation
  belongs_to :incoming_webhook, optional: true

  validates :direction, presence: true
  validates :role, presence: true
  validates :source, presence: true
  validates :event_type, presence: true
  validates :message_type, presence: true
  validates :status, presence: true

  scope :recent_first, -> { order(Arel.sql("COALESCE(received_at, sent_at) DESC"), created_at: :desc) }
  scope :customer_messages, -> { where(role: "customer") }
  scope :assistant_messages, -> { where(role: "assistant") }

  def inbound?
    direction == "inbound"
  end

  def outbound?
    direction == "outbound"
  end

  def summary
    content.presence || text.presence || payload.dig("message", "text").presence || message_type
  end

  def timestamp
    received_at || sent_at || created_at
  end
end
