# A button shown under a DM reply. Dms::QuickReplyPicker decides when; Dms::QuickReplyAction runs a tap.
class DmQuickReply < ApplicationRecord
  # When the buttons show. A new moment needs a rule in Dms::QuickReplyPicker.
  MOMENTS = %w[product_shared ask_city confirm_details].freeze
  # What a tap does. A new action needs a branch in Dms::QuickReplyAction.
  ACTIONS = %w[wants_item has_question set_city type_city use_saved change_details ask_ai].freeze
  MOMENT_LABELS = {
    "product_shared" => "After a product is shared", "ask_city" => "When the bot asks for the city",
    "confirm_details" => "When the bot asks to use saved details"
  }.freeze
  ACTION_LABELS = {
    "wants_item" => "Wants the item", "has_question" => "Has a question", "set_city" => "Sets the city",
    "type_city" => "Asks them to type the city", "use_saved" => "Uses the saved details",
    "change_details" => "Asks for new details", "ask_ai" => "Asks the AI"
  }.freeze
  LANGUAGES = %w[english roman_urdu urdu].freeze
  PAYLOAD_PREFIX = "btn:".freeze
  # Instagram's limits.
  TITLE_LIMIT = 20
  MAX_SHOWN = 13

  validates :moment, inclusion: { in: MOMENTS }
  validates :action, inclusion: { in: ACTIONS }
  validates :value, presence: true, if: -> { action == "set_city" }
  validate :titles_fit

  scope :shown_at, ->(moment) { where(active: true, moment: moment).order(:position, :id).limit(MAX_SHOWN) }

  # The button behind a tap, if it still exists and is switched on.
  def self.from_payload(payload)
    id = payload.to_s.delete_prefix(PAYLOAD_PREFIX)
    return if id == payload.to_s || id !~ /\A\d+\z/

    find_by(id: id, active: true)
  end

  def title_for(language)
    titles[language].presence || titles["english"]
  end

  def reply_text_for(language)
    reply_texts[language].presence || reply_texts["english"].presence
  end

  def to_instagram(language)
    { content_type: "text", title: title_for(language), payload: "#{PAYLOAD_PREFIX}#{id}" }
  end

  private

  def titles_fit
    errors.add(:titles, "need an English label") if titles["english"].blank?
    titles.each do |language, title|
      errors.add(:titles, "#{language} is longer than #{TITLE_LIMIT} characters") if title.to_s.length > TITLE_LIMIT
    end
  end
end
