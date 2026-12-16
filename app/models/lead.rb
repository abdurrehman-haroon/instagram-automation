# One visit by a customer who asked about items. Its stage only goes up; the team is emailed once, when it is ready.
# When a handoff ends the lead is closed, and the customer's next message opens a new one.
class Lead < ApplicationRecord
  STAGES = %w[browsing interested contactable ready].freeze

  belongs_to :instagram_conversation
  belongs_to :instagram_contact
  has_many :customer_items, -> { order(:number) }, dependent: :nullify, inverse_of: :lead

  validates :stage, inclusion: { in: STAGES }
  validate :one_open_lead_per_chat

  scope :open, -> { where(closed_at: nil) }
  scope :closed, -> { where.not(closed_at: nil) }
  scope :newest_first, -> { order(updated_at: :desc, id: :desc) }

  def open?
    closed_at.nil?
  end

  def raise_stage!(new_stage)
    return if STAGES.index(new_stage) <= STAGES.index(stage)

    update!(stage: new_stage, ready_at: (Time.current if new_stage == "ready") || ready_at)
  end

  def close!
    update!(closed_at: Time.current) if open?
  end

  # Ready needs everything the team asks for: the items, a number to call, the city and the delivery address.
  # A number counts on its own when the customer gave it in this visit.
  def stage_for(contact, phone_given: false)
    wanted = customer_items.any?(&:wants?)
    phone = contact.phone_number.present?
    return "ready" if wanted && phone && contact.city.present? && contact.address.present?
    return "contactable" if phone && (wanted || phone_given)
    return "interested" if wanted

    "browsing"
  end

  def title
    "Lead ##{id}"
  end

  def wanted_items
    customer_items.select(&:wants?)
  end

  def next_item_number
    (customer_items.maximum(:number) || 0) + 1
  end

  private

  def one_open_lead_per_chat
    return unless open? && instagram_conversation_id

    others = Lead.open.where(instagram_conversation_id: instagram_conversation_id).where.not(id: id)
    errors.add(:base, "This chat already has an open lead. Close it first.") if others.exists?
  end
end
