class InstagramContact < ApplicationRecord
  include HasExternalLogPayload
  UpsertResult = Struct.new(:contact, :created, :missing_name, keyword_init: true) do
    def sync_profile?
      created || missing_name
    end
  end

  has_many :instagram_conversations, dependent: :destroy
  has_many :instagram_messages, dependent: :destroy
  has_many :instagram_comments, dependent: :nullify
  has_many :leads, dependent: :destroy
  has_many :customer_items, dependent: :destroy

  LANGUAGES = %w[english urdu roman_urdu].freeze
  validates :language, inclusion: { in: LANGUAGES }, allow_nil: true

  # What the team said this person is. Blank until they say.
  KINDS = %w[customer personal test].freeze
  validates :kind, inclusion: { in: KINDS }, allow_nil: true

  # A form sends line breaks as \r\n, which would make an untouched address look edited.
  normalizes :address, with: ->(address) { address.gsub("\r\n", "\n").strip }

  before_save :note_who_added_details

  validates :ig_scoped_user_id, presence: true, uniqueness: true

  scope :personal, -> { where(kind: "personal") }
  scope :test, -> { where(kind: "test") }
  # Looks like a friend of the owner, but the team hasn't said yet.
  scope :maybe_personal, -> { where(kind: nil).where.not(maybe_personal_at: nil) }
  # Everyone else: the people the numbers and leads are about.
  scope :shoppers, -> { where(kind: "customer").or(where(kind: nil, maybe_personal_at: nil)) }

  scope :recent_first, -> { order(last_seen_at: :desc, updated_at: :desc) }
  scope :profile_sync_due, ->(cutoff = 7.days.ago) { where.not(ig_scoped_user_id: [ nil, "" ]).where("updated_at < ?", cutoff) }

  def display_name
    username.presence || name.presence || ig_scoped_user_id
  end

  def personal?
    kind == "personal"
  end

  def test?
    kind == "test"
  end

  def maybe_personal?
    kind.nil? && maybe_personal_at.present?
  end

  # A friend or relative: the bot never writes to them, and they are left out of the numbers. Their chat is kept.
  def mark_personal!
    transaction do
      update!(kind: "personal", maybe_personal_at: nil)
      instagram_conversations.select(&:handoff_active?).each(&:resolve_handoff!)
    end
  end

  # Someone on the team trying the bot: it answers them as usual, but they are left out of the numbers.
  def mark_test!
    update!(kind: "test", maybe_personal_at: nil)
  end

  # The bot answers what they write from now on, not what they wrote while it was quiet.
  def mark_customer!
    transaction do
      update!(kind: "customer", maybe_personal_at: nil)
      instagram_conversations.each { |chat| chat.update!(last_ai_processed_message_id: chat.instagram_messages.maximum(:id)) }
    end
  end

  # "team" when they typed this detail in on the dashboard, "bot" when it came from the chat, nil when it isn't known.
  def detail_source(field)
    details_by[field.to_s]
  end

  # Saves what the team entered on the dashboard, and moves the open lead forward with it. False when it isn't valid.
  def save_from_team(attributes)
    @saved_by_team = true
    assign_attributes(attributes.transform_values { |value| value.to_s.strip.presence })
    self.details_updated_at = Time.current
    transaction do
      next false unless save

      given = Lead::DETAILS.select { |_name, field| saved_change_to_attribute?(field) && self[field].present? }.keys
      leads.open.each { |lead| lead.take_team_details!(given) }
      true
    end
  ensure
    @saved_by_team = false
  end

  def self.upsert_from_instagram_identity!(ig_scoped_user_id:, username: nil, name: nil, seen_at: nil, payload: {})
    normalized_id = ig_scoped_user_id.to_s.strip.presence
    return if normalized_id.blank?

    contact = find_or_initialize_by(ig_scoped_user_id: normalized_id)
    created = contact.new_record?
    contact.username ||= username.to_s.strip.presence
    contact.name ||= name.to_s.strip.presence
    contact.last_seen_at = [ contact.last_seen_at, seen_at, Time.current ].compact.max
    contact.payload = contact.payload.deep_merge(payload) if payload.present?
    contact.save!

    UpsertResult.new(contact: contact, created: created, missing_name: contact.name.blank?)
  end

  private

  # Only the ones that really changed: a form sends every field, also the untouched ones.
  def note_who_added_details
    changed = Lead::DETAILS.values.map(&:to_s).select { |field| will_save_change_to_attribute?(field) }
    return if changed.empty?

    given = changed.select { |field| self[field].present? }
    self.details_by = details_by.except(*changed).merge(given.index_with(@saved_by_team ? "team" : "bot"))
  end
end
