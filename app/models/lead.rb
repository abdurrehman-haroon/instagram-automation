# One visit by a customer who asked about items. Its stage only goes up; the team is emailed once, when it is ready.
# When a handoff ends the lead is closed, and the customer's next message opens a new one.
class Lead < ApplicationRecord
  STAGES = %w[browsing interested contactable ready].freeze
  # What the team needs from the customer, and where it is kept on the contact.
  DETAILS = { "phone" => :phone_number, "city" => :city, "address" => :address }.freeze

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

    self.ready_at = Time.current if new_stage == "ready"
    update!(stage: new_stage)
  end

  def close!
    update!(closed_at: Time.current) if open?
  end

  # Details the team still needs. A settled one (refused, or asked twice with no answer) is not chased any more.
  def self.missing_details(contact, settled = [])
    missing = DETAILS.select { |_name, field| contact[field].blank? }.keys
    missing - settled
  end

  # Details saved from an earlier visit that the customer hasn't confirmed in this one. The bot asks
  # "same as last time?" before the team relies on them. A settled detail (refused, or asked twice) isn't
  # asked about, and "confirm" settled means they ignored the question twice: the team checks them then.
  def unconfirmed_details(contact, settled = [])
    return [] if settled.include?("confirm")

    DETAILS.select { |name, field| contact[field].present? && confirmed_details.exclude?(name) }.keys - settled
  end

  def confirm_details!(names)
    added = names.to_a & DETAILS.keys
    update!(confirmed_details: confirmed_details | added) if (added - confirmed_details).any?
  end

  # Ready needs a wanted item and every detail given, confirmed or settled, so a refusal still reaches the team,
  # who can reply in Instagram DMs. A number counts on its own when the customer gave it in this visit.
  def stage_for(contact, phone_given: false, settled: [])
    wanted = customer_items.any?(&:wants?)
    phone = contact.phone_number.present?
    return "ready" if wanted && Lead.missing_details(contact, settled).empty? && unconfirmed_details(contact, settled).empty?
    return "contactable" if phone && (wanted || phone_given)
    return "interested" if wanted

    "browsing"
  end

  def title
    "Lead ##{id}"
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
