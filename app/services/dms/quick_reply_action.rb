module Dms
  # Answers a tapped button without the AI: returns the same shape as Ai::ReplyComposer, so the turn carries on as usual.
  class QuickReplyAction
    REPLIES = {
      "english" => {
        "phone_and_city" => "Great! Please send your WhatsApp number and city, and our team will confirm the price and delivery.",
        "phone" => "Great! Please send your WhatsApp number, and our team will confirm the price and delivery.",
        "city" => "Great! Which city should we deliver to?",
        "product" => "Great! Which item would you like? Please share the post or link.",
        "done" => "Thank you! Our team will contact you shortly to confirm everything. Please send your full delivery address here too.",
        "question" => "Sure, what would you like to know?"
      },
      "roman_urdu" => {
        "phone_and_city" => "Zabardast! Apna WhatsApp number aur shehar bhej dein, hamari team price aur delivery confirm kar degi.",
        "phone" => "Zabardast! Apna WhatsApp number bhej dein, hamari team price aur delivery confirm kar degi.",
        "city" => "Zabardast! Delivery kis shehar mein karni hai?",
        "product" => "Zabardast! Aap ko kaun sa item chahiye? Post ya link share kar dein.",
        "done" => "Shukriya! Hamari team jald aap se raabta kar ke sab confirm kar degi. Apna poora delivery address bhi yahan bhej dein.",
        "question" => "Zaroor, aap kya poochna chahte hain?"
      },
      "urdu" => {
        "phone_and_city" => "بہت خوب! اپنا واٹس ایپ نمبر اور شہر بھیج دیں، ہماری ٹیم قیمت اور ڈیلیوری کنفرم کر دے گی۔",
        "phone" => "بہت خوب! اپنا واٹس ایپ نمبر بھیج دیں، ہماری ٹیم قیمت اور ڈیلیوری کنفرم کر دے گی۔",
        "city" => "بہت خوب! ڈیلیوری کس شہر میں کرنی ہے؟",
        "product" => "بہت خوب! آپ کو کون سا آئٹم چاہیے؟ پوسٹ یا لنک شیئر کر دیں۔",
        "done" => "شکریہ! ہماری ٹیم جلد آپ سے رابطہ کر کے سب کنفرم کر دے گی۔ اپنا پورا ڈیلیوری ایڈریس بھی یہاں بھیج دیں۔",
        "question" => "ضرور، آپ کیا پوچھنا چاہتے ہیں؟"
      }
    }.freeze

    # The button tapped in this batch, if the batch is only that tap and the button answers without the AI.
    def self.button_for(batch)
      return if batch.messages.size != 1

      button = DmQuickReply.from_payload(batch.messages.first.payload.dig("message", "quick_reply", "payload"))
      button unless button.nil? || button.action == "ask_ai"
    end

    def initialize(button:, state:)
      @button = button
      @state = state
    end

    def call
      # The same facts the AI would report, filled in from the button.
      facts = {
        "language" => language, "product_reference" => nil, "wants_to_buy" => button.action == "wants_item" ? "yes" : "unclear",
        "refused" => "none", "wants_human" => false, "inappropriate" => false,
        "city" => (button.value if button.action == "set_city"), "size" => nil, "image_description" => nil
      }

      key = button.action == "has_question" ? "question" : next_step(city_given: facts["city"].present?)
      facts["asked"] = { "phone_and_city" => "phone", "phone" => "phone", "city" => "city", "product" => "product" }[key] || "none"

      {
        "reply_text" => button.reply_text_for(language) || REPLIES.dig(language, key),
        "facts" => facts,
        "llm_metadata" => { "quick_reply_id" => button.id, "quick_reply_action" => button.action }
      }
    end

    private

    attr_reader :button, :state

    def language
      state["language"].presence_in(DmQuickReply::LANGUAGES) || "english"
    end

    # What to ask for next, never something refused or asked twice already.
    def next_step(city_given:)
      return "product" if state["product_reference_value"].blank?

      phone = state.dig("customer_details", "phone").blank? && may_ask?("phone")
      city = !city_given && state.dig("customer_details", "city").blank? && may_ask?("city")
      return "phone_and_city" if phone && city
      return "phone" if phone
      return "city" if city

      "done"
    end

    def may_ask?(detail)
      state["refused"].exclude?(detail) && state.dig("ask_counts", detail).to_i < Ai::ReplyComposer::MAX_ASKS
    end
  end
end
