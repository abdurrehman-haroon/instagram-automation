# One visit by a customer who asked about items. Its stage only goes up; the team is emailed once, when it is ready.
# When a handoff ends the lead is closed, and the customer's next message opens a new one.
class Lead < ApplicationRecord
  include FromShoppers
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
  scope :ready_first, -> { order(Arel.sql("CASE leads.stage WHEN 'ready' THEN 0 WHEN 'contactable' THEN 1 WHEN 'interested' THEN 2 ELSE 3 END"), updated_at: :desc, id: :desc) }

  # The leads page: open leads with ready ones first, or closed ones newest first, by stage and a search on the customer.
  def self.for_list(state: nil, stage: nil, query: nil)
    leads = from_shoppers
    leads = state == "closed" ? leads.closed.order(closed_at: :desc, id: :desc) : leads.open.ready_first
    leads = leads.where(stage: stage) if stage.presence_in(STAGES)
    if query.present?
      leads = leads.joins(:instagram_contact).where(
        "instagram_contacts.name ILIKE :q OR instagram_contacts.username ILIKE :q OR instagram_contacts.phone_number ILIKE :q OR instagram_contacts.city ILIKE :q",
        q: "%#{sanitize_sql_like(query.strip)}%"
      )
    end
    leads.includes(:instagram_contact, :instagram_conversation, :customer_items).limit(200)
  end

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

  # The team entered these on the dashboard: they count as given in this visit, even if the customer refused them, so the
  # bot doesn't ask for them. It goes to contactable at most: ready is for an order the customer was shown.
  def take_team_details!(names)
    return if names.empty?

    confirm_details!(names)
    chat = instagram_conversation
    chat.update!(refused: chat.refused - names) if chat.refused.intersect?(names)
    now = stage_for(instagram_contact, phone_given: names.include?("phone"))
    raise_stage!(now == "ready" ? "contactable" : now)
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

  # Everything was collected, and the team has the order, but the customer never said it is right.
  def awaiting_order_confirmation?
    stage == "ready" && order_confirmed_at.nil?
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
