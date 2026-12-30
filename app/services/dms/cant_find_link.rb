module Dms
  # "I can't find the link": the customer is sent to Amazon UK with the postcode to enter there, and if it isn't there
  # either, the team looks for it. In code, since the AI skips the steps. The postcode is the one in the FAQ about Amazon,
  # so the business changes it on the Knowledge page.
  class CantFindLink
    AMAZON = "https://www.amazon.co.uk".freeze
    POSTCODE = /\b[A-Z]{1,2}\d[A-Z\d]?\s*\d[A-Z]{2}\b/

    TEXTS = {
      "english" => {
        amazon: "No problem! Please look for it on Amazon UK: #{AMAZON} and send us the product link.",
        postcode: "When it asks for a delivery location, enter this postcode (postal code): %{postcode}",
        team: "No problem! Please send a screenshot or the full name of the item, and our team will look for it."
      },
      "roman_urdu" => {
        amazon: "Koi baat nahi! Aap isay Amazon UK par dekh lein: #{AMAZON} aur product ka link bhej dein.",
        postcode: "Jab wahan delivery location poochi jaye to yeh postcode (postal code) daal dein: %{postcode}",
        team: "Koi baat nahi! Item ka screenshot ya poora naam bhej dein, hamari team dhoond legi."
      },
      "urdu" => {
        amazon: "کوئی بات نہیں! آپ اسے Amazon UK پر دیکھ لیں: #{AMAZON} اور پروڈکٹ کا لنک بھیج دیں۔",
        postcode: "جب وہاں ڈیلیوری لوکیشن پوچھی جائے تو یہ پوسٹ کوڈ (پوسٹل کوڈ) ڈال دیں: %{postcode}",
        team: "کوئی بات نہیں! آئٹم کا اسکرین شاٹ یا پورا نام بھیج دیں، ہماری ٹیم ڈھونڈ لے گی۔"
      }
    }.freeze

    NOT_FOUND = /\b(?:can'?t|cannot|can not|couldn'?t|could not|unable to|not able to|didn'?t|did not)\s+(?:find|get|locate|see)\b|\b(?:nahi|nahin|nai|nhi)\s+(?:mil|mila|mili|mill)\b|نہیں\s+مل/i
    NO_LINK = /\b(?:no|don'?t have|do not have|without)\s+(?:a |the |any |uk )*link\b|\blink\s+(?:nahi|nahin|nai|nhi)\b|لنک\s+نہیں/i
    PLACE = /\b(?:links?|website|site|amazon|online|uk)\b|لنک|ویب|ایمیزون/i
    # "I can't find it" is about the link only when the bot has just asked for one.
    IT = /\b(?:it|this|that|one|item|product|yeh|ye)\b|یہ|\A\W*(?:can'?t|cannot|couldn'?t)\s+find\W*\z|\A\W*nahi\s+mil/i
    LINK_ASKED = /\blinks?\b|لنک/i
    # Something they didn't receive, or can't find on our own page.
    OTHER = /\b(?:order|parcel|delivery|your (?:shop|store|page|number|post)|price|refund|reply)\b/i

    def initialize(batch:, conversation:, faqs:)
      @batch = batch
      @conversation = conversation
      @faqs = Array(faqs)
    end

    def matches?
      return false if batch.external_product_links.present? || batch.image_urls.present? || batch.shared_content.present?
      return false if text.match?(OTHER)
      return true if text.match?(NO_LINK)

      text.match?(NOT_FOUND) && (text.match?(PLACE) || (text.match?(IT) && last_reply.match?(LINK_ASKED)))
    end

    def reply_text(language)
      texts = TEXTS.fetch(language.to_s, TEXTS["english"])
      return texts[:team] if text.match?(/amazon|ایمیزون/i) || last_reply.include?(AMAZON)

      [ texts[:amazon], (format(texts[:postcode], postcode: postcode) if postcode) ].compact.join(" ")
    end

    private

    attr_reader :batch, :conversation, :faqs

    def text
      @text ||= batch.messages.filter_map(&:customer_text).join(" ").tr("’", "'")
    end

    def last_reply
      @last_reply ||= conversation.instagram_messages.outbound_scope.not_failed.order(:id).last&.content.to_s
    end

    def postcode
      @postcode ||= faqs.filter_map { |faq| faq["answer"].to_s[POSTCODE] if faq["answer"].to_s.match?(/amazon/i) }.first
    end
  end
end
