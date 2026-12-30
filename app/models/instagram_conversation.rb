class InstagramConversation < ApplicationRecord
  include FromShoppers
  include ActsAsStatusable
  include HasExternalLogPayload

  # Where the chat is in the sale. Workflow::StateResolver sets it after every turn.
  STAGES = %w[
    new_or_unclear needs_product_reference needs_buyer_intent needs_phone needs_city needs_address
    has_product_reference ready_for_human soft_closed
  ].freeze
  # The dashboard status for each stage. The disposition is the stage itself.
  STATUS_BY_STAGE = {
    "new_or_unclear" => "awaiting_customer",
    "needs_product_reference" => "needs_reference",
    "needs_buyer_intent" => "human_review_recommended",
    "has_product_reference" => "human_review_recommended",
    "needs_phone" => "needs_customer_details",
    "needs_city" => "needs_customer_details",
    "needs_address" => "needs_customer_details",
    "ready_for_human" => "ready_for_human_followup",
    "soft_closed" => "soft_closed"
  }.freeze
  # The columns the bot keeps about a chat between turns.
  CHAT_STATE_COLUMNS = %w[stage refused ask_counts last_asked inappropriate_quiet].freeze

  # Meta only allows free-form replies for 24 hours after the customer's last message.
  REPLY_WINDOW = 23.hours
  TEAM_CHAT_WINDOW = 14.days
  CLOSING_WORDS = %w[
    ok okay oki oky k thanks thank you so much a lot alot thx shukriya shukria theek hai thik acha bye allah hafiz
    jazakallah شکریہ ٹھیک ہے اچھا
  ].freeze

  belongs_to :instagram_contact
  has_many :instagram_messages, dependent: :destroy
  has_many :leads, dependent: :destroy
  has_many :customer_items, dependent: :destroy

  validates :instagram_contact_id, uniqueness: true
  validates :stage, inclusion: { in: STAGES }

  scope :recent_first, -> { order(last_message_at: :desc, updated_at: :desc) }
  scope :with_customer, -> { includes(:instagram_contact, :status, :disposition) }
  scope :handoff_active_scope, -> { where(handoff_active: true) }
  scope :missing_phone, -> { joins(:instagram_contact).where("instagram_contacts.phone_number IS NULL OR instagram_contacts.phone_number = ''") }
  scope :missing_city, -> { joins(:instagram_contact).where("instagram_contacts.city IS NULL OR instagram_contacts.city = ''") }
  scope :recent, -> { where("last_message_at >= ?", 7.days.ago) }

  before_validation :assign_default_status_and_disposition, on: :create

  def title
    instagram_contact&.display_name || platform_conversation_id || "Conversation #{id}"
  end

  def open_lead
    leads.open.first
  end

  def open_lead!
    open_lead || leads.create!(instagram_contact: instagram_contact)
  end

def activate_handoff!(reason: nil)
  attributes = { handoff_active: true }
  attributes[:handoff_at] = Time.current unless handoff_active? && handoff_at.present?
  # The disposition says why, when the reason has one of its own.
  disposition = %w[user_requested_human ready_for_human_followup].include?(reason.to_s) ? reason.to_s : "handoff_active"
  update!(attributes.merge(status_and_disposition("handoff_active", disposition)))
end

def resolve_handoff!
  # The admin has dealt with everything so far, so the bot should not answer it again.
  attributes = { handoff_active: false, last_ai_processed_message_id: instagram_messages.maximum(:id) }
  update!(attributes.merge(status_and_disposition("closed", "resolved")))
end
  def latest_customer_message
    instagram_messages.customer_scope.inbound_scope.recent_first.first
  end

  # What the bot remembers about the chat, as one hash a turn can work on and then save with
  # update!(state.slice(*CHAT_STATE_COLUMNS)). The language is the customer's, kept on their contact.
  def chat_state
    attributes.slice(*CHAT_STATE_COLUMNS).merge("language" => instagram_contact&.language || "unknown")
  end

  def handoff_cooldown_active?(business_content:)
    return false unless handoff_active?

    pause_ends_at = handoff_ends_at(business_content: business_content)
    pause_ends_at.present? && pause_ends_at > Time.current
  end

  def handoff_ends_at(business_content:)
    # A human reply from before this handoff must not expire it early.
    anchor_time = [ last_human_message_at, handoff_at ].compact.max
    anchor_time + business_content.cool_off_period_hours.hours if anchor_time
  end

  # The team wrote first and only shared reels or posts, without a word: that is how the owner writes to friends.
  def only_shared_by_team?
    return false if leads.exists? || instagram_messages.assistant_scope.not_failed.exists?

    messages = instagram_messages.order(:id).limit(50).to_a
    messages.first&.human? && messages.select(&:human?).all? { |message| message.content.blank? && message.message_type.in?(%w[shared_post other]) }
  end

  # Whether a person on the team wrote here lately, so what the customer says is probably about that.
  def team_wrote_recently?
    instagram_messages.where(role: :human).where("COALESCE(sent_at, created_at) > ?", TEAM_CHAT_WINDOW.ago).exists?
  end

  def clear_handoff_if_expired!(business_content:)
    return false unless handoff_active?
    return false if handoff_cooldown_active?(business_content: business_content)

    if unanswered_customer_messages.any?
      resume_without_answering!(handoff_ends_at(business_content: business_content) || Time.current)
    else
      reset_handoff_state!
    end
    true
  end

  # Customer messages nobody has replied to yet, while Meta still lets us answer them.
  # Ignores a trailing "ok" or "thanks", which needs no reply.
  def unanswered_customer_messages
    last_reply_id = instagram_messages.outbound_scope.not_failed.maximum(:id) || 0
    waiting = instagram_messages.inbound_scope.customer_scope.where("instagram_messages.id > ?", last_reply_id).order(:id).to_a
    return [] if waiting.empty? || waiting.last.best_timestamp < REPLY_WINDOW.ago
    return [] if waiting.all? { |message| closing_message?(message.content) }

    waiting
  end

  # Ends the pause but keeps what is known about the customer. Messages sent during the pause were for the team,
  # so the bot never answers them. One sent after it ended is answered as usual.
  def resume_without_answering!(pause_ended_at)
    sent_during_pause = instagram_messages.where(
      "COALESCE(instagram_messages.received_at, instagram_messages.sent_at, instagram_messages.created_at) <= ?", pause_ended_at
    )
    attributes = {
      handoff_active: false, handoff_at: nil, last_human_message_at: nil,
      last_ai_processed_message_id: [ last_ai_processed_message_id, sent_during_pause.maximum(:id) ].compact.max
    }
    update!(attributes.merge(status_and_disposition("active", "general")))
  end

  def awaiting_requested_person?
    handoff_active? && disposition&.slug == "user_requested_human" &&
      (last_human_message_at.nil? || last_human_message_at < handoff_at)
  end

  # The team has dealt with this visit. Its lead is closed, so the customer's next message opens a new one, and
  # what was asked or refused starts over. Their items, details, language and the chat's history and summary stay.
  def reset_handoff_state!
    open_lead&.close!
    attributes = { handoff_active: false, handoff_at: nil, last_human_message_at: nil,
      stage: "new_or_unclear", refused: [], ask_counts: {}, last_asked: nil, inappropriate_quiet: false,
      last_ai_processed_message_id: instagram_messages.maximum(:id),
      follow_up_sent_at: nil }
    update!(attributes.merge(status_and_disposition("active", "general")))
  end

  def apply_workflow_status!
    new_status = status_and_disposition(STATUS_BY_STAGE.fetch(stage), stage)
    update!(new_status) if status_id != new_status[:status].id || disposition_id != new_status[:disposition]&.id
  end

  private

  # Only words like "ok" and "thanks", or just emoji. A bare "??" is a nudge, not a goodbye.
  def closing_message?(text)
    return false if text.blank? || text.match?(/[?؟]/)

    (text.downcase.scan(/[[:alpha:]]+/) - CLOSING_WORDS).empty? && !text.match?(/\d/)
  end

  def assign_default_status_and_disposition
    assign_attributes(status_and_disposition("active", "general")) if status.nil?
  end

  # The status, and its disposition of that name (or its first one, if it has none by that name).
  def status_and_disposition(status_slug, disposition_slug)
    status = self.class.status_by_slug!(status_slug)
    disposition = status.dispositions.active.find_by(slug: disposition_slug) || status.dispositions.active.first
    { status: status, disposition: disposition }
  end
end
