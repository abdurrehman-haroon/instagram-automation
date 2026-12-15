module Dms
  # Sends customers who ask about another page's products (furniture, for example) to that page,
  # with a fixed reply and no lead. Off while DM settings has no other page username.
  class OtherPageRedirect
    REPLIES = {
      "english" => "This item is from our home and furniture page. Please message @%{username} there and their team will help you: %{url}",
      "roman_urdu" => "Yeh item hamare home aur furniture page ka hai. Please wahan @%{username} ko message karein, unki team aap ki madad karegi: %{url}",
      "urdu" => "یہ آئٹم ہمارے ہوم اور فرنیچر پیج کا ہے۔ براہ کرم وہاں @%{username} کو میسج کریں، ان کی ٹیم آپ کی مدد کرے گی: %{url}"
    }.freeze
    URDU_SCRIPT = /\p{Arabic}/
    ROMAN_URDU_WORDS = /\b(hai|hain|kya|kia|chahiye|kitne|kitna|kitni|ka|ki|ke|mujhe|aap|ap|krdo|karein|batao|bata)\b/i

    def initialize(batch:, state:, settings: DmSetting.current)
      @batch = batch
      @state = state
      @settings = settings
    end

    def enabled?
      username.present?
    end

    # A topic word (or its plural) in what the customer wrote or said, or in the title of the post or ad they replied to.
    def matches?
      return false unless enabled? && topics_pattern

      texts = batch.messages.filter_map(&:customer_text) + batch.shared_content.to_a.filter_map { |item| item["title"] }
      texts.any? { |text| text.match?(topics_pattern) }
    end

    # The same shape the AI returns. language is the AI's guess when it ran, otherwise worked out here.
    def call(language: nil)
      language = language.presence_in(REPLIES.keys) || guess_language
      facts = {
        "language" => language, "product_reference" => nil, "wants_to_buy" => "unclear", "refused" => "none",
        "asked" => "none", "wants_human" => false, "inappropriate" => false, "city" => nil, "size" => nil,
        "image_description" => nil, "other_page" => true
      }

      {
        "reply_text" => reply_text(language),
        "facts" => facts,
        "llm_metadata" => { "other_page" => username }
      }
    end

    def reply_text(language)
      format(REPLIES.fetch(language, REPLIES["english"]), username: username, url: "https://www.instagram.com/#{username}/")
    end

    private

    attr_reader :batch, :settings, :state

    def username
      settings.other_page_username.to_s.strip.delete_prefix("@").presence
    end

    def topics_pattern
      topics = settings.other_page_topics.map { |topic| topic.to_s.strip.downcase }.compact_blank
      return if topics.empty?

      @topics_pattern ||= /\b(#{topics.map { |topic| Regexp.escape(topic) }.join("|")})s?\b/i
    end

    def guess_language
      text = batch.messages.filter_map(&:customer_text).join(" ")
      return "urdu" if text.match?(URDU_SCRIPT)
      return "roman_urdu" if text.match?(ROMAN_URDU_WORDS)

      state["language"].presence_in(REPLIES.keys) || "english"
    end
  end
end
