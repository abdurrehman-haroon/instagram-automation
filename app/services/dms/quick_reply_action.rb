module Dms
  # Answers a tapped button without the AI: returns the same shape as Ai::ReplyComposer, so the turn carries on as usual.
  class QuickReplyAction
    REPLIES = {
      "english" => {
        "phone_and_city" => "Great! Please send your WhatsApp number and city, and our team will confirm the price and delivery.",
        "phone" => "Great! Please send your WhatsApp number, and our team will confirm the price and delivery.",
        "city" => "Great! Which city should we deliver to?",
        "product" => "Great! Which item would you like? Please share the post or link.",
        "address" => "Great! Please send your full delivery address.",
        "done" => "Thank you! Our team will contact you shortly to confirm everything.",
        "question" => "Sure, what would you like to know?",
        "confirm" => "Great! Should we use your details from last time?",
        "type_city" => "Sure, please type your city.",
        "new_details" => "No problem! Please send the details that changed.",
        "confirm_rest" => "Should we use your other details from last time?"
      },
      "roman_urdu" => {
        "phone_and_city" => "Zabardast! Apna WhatsApp number aur shehar bhej dein, hamari team price aur delivery confirm kar degi.",
        "phone" => "Zabardast! Apna WhatsApp number bhej dein, hamari team price aur delivery confirm kar degi.",
        "city" => "Zabardast! Delivery kis shehar mein karni hai?",
        "product" => "Zabardast! Aap ko kaun sa item chahiye? Post ya link share kar dein.",
        "address" => "Zabardast! Apna poora delivery address bhej dein.",
        "done" => "Shukriya! Hamari team jald aap se raabta kar ke sab confirm kar degi.",
        "question" => "Zaroor, aap kya poochna chahte hain?",
        "confirm" => "Zabardast! Kya pichli dafa wali details use karein?",
        "type_city" => "Zaroor, apna shehar likh dein.",
        "new_details" => "Koi baat nahi! Jo details badli hain woh bhej dein.",
        "confirm_rest" => "Kya baqi details pichli dafa wali use karein?"
      },
      "urdu" => {
        "phone_and_city" => "بہت خوب! اپنا واٹس ایپ نمبر اور شہر بھیج دیں، ہماری ٹیم قیمت اور ڈیلیوری کنفرم کر دے گی۔",
        "phone" => "بہت خوب! اپنا واٹس ایپ نمبر بھیج دیں، ہماری ٹیم قیمت اور ڈیلیوری کنفرم کر دے گی۔",
        "city" => "بہت خوب! ڈیلیوری کس شہر میں کرنی ہے؟",
        "product" => "بہت خوب! آپ کو کون سا آئٹم چاہیے؟ پوسٹ یا لنک شیئر کر دیں۔",
        "address" => "بہت خوب! اپنا پورا ڈیلیوری ایڈریس بھیج دیں۔",
        "done" => "شکریہ! ہماری ٹیم جلد آپ سے رابطہ کر کے سب کنفرم کر دے گی۔",
        "question" => "ضرور، آپ کیا پوچھنا چاہتے ہیں؟",
        "confirm" => "بہت خوب! کیا پچھلی بار والی تفصیلات استعمال کریں؟",
        "type_city" => "ضرور، اپنا شہر لکھ دیں۔",
        "new_details" => "کوئی بات نہیں! جو تفصیلات بدلی ہیں وہ بھیج دیں۔",
        "confirm_rest" => "کیا باقی تفصیلات پچھلی بار والی استعمال کریں؟"
      }
    }.freeze
    # What each reply asks the customer for, as the AI would report it.
    ASKED_FOR = { "phone_and_city" => "phone", "phone" => "phone", "city" => "city", "address" => "address", "product" => "product",
      "confirm" => "confirm", "type_city" => "city" }.freeze
    # How the saved details are listed under "same as last time?".
    DETAIL_LABELS = {
      "english" => { "phone" => "Number", "city" => "City", "address" => "Address" },
      "roman_urdu" => { "phone" => "Number", "city" => "Shehar", "address" => "Address" },
      "urdu" => { "phone" => "نمبر", "city" => "شہر", "address" => "پتہ" }
    }.freeze
    # Buttons answered with a fixed reply of their own, whatever is still missing.
    FIXED_KEYS = { "has_question" => "question", "type_city" => "type_city", "change_details" => "new_details" }.freeze

    # The saved details listed under "same as last time?", one per line, exactly as saved.
    def self.saved_lines(contact:, names:, language:)
      labels = DETAIL_LABELS.fetch(language.to_s, DETAIL_LABELS["english"])
      names.map { |name| "#{labels.fetch(name)}: #{contact[Lead::DETAILS.fetch(name)]}" }.join("\n")
    end

    # The button tapped in this batch, if the batch is only that tap and the button answers without the AI.
    def self.button_for(batch)
      return if batch.messages.size != 1

      button = DmQuickReply.from_payload(batch.messages.first.payload.dig("message", "quick_reply", "payload"))
      button unless button.nil? || button.action == "ask_ai"
    end

    def initialize(button:, state:, contact:, has_items:, lead: nil)
      @button = button
      @state = state
      @contact = contact
      @has_items = has_items
      @lead = lead
    end

    def call
      # The same facts the AI would report, filled in from the button.
      facts = Ai::OutputValidator.neutral_facts(language).merge(
        "wants_to_buy" => button.action == "wants_item" ? "yes" : "unclear",
        "city" => (button.value if button.action == "set_city"),
        "use_saved_details" => button.action == "use_saved"
      )

      key = FIXED_KEYS[button.action] || next_step(city_given: facts["city"].present?)
      facts["asked"] = ASKED_FOR.fetch(key, "none")
      text = button.reply_text_for(language) || REPLIES.dig(language, key)

      {
        "reply_text" => text,
        "facts" => facts,
        "llm_metadata" => { "quick_reply_id" => button.id, "quick_reply_action" => button.action }
      }
    end

    private

    attr_reader :button, :contact, :has_items, :lead, :state

    def language
      state["language"].presence_in(DmQuickReply::LANGUAGES) || "english"
    end

    # What to ask for next, never something refused or asked twice already.
    def next_step(city_given:)
      return "product" unless has_items
      return "confirm" if unconfirmed.any? && may_ask?("confirm")

      phone = contact.phone_number.blank? && may_ask?("phone")
      city = !city_given && contact.city.blank? && may_ask?("city")
      return "phone_and_city" if phone && city
      return "phone" if phone
      return "city" if city
      return "address" if contact.address.blank? && may_ask?("address")

      "done"
    end

    # Saved from an earlier visit and not confirmed in this one. "Yes, same" confirms them all.
    def unconfirmed
      return [] if button.action == "use_saved"

      settled = Workflow::StateResolver.settled(state)
      (lead || Lead.new).unconfirmed_details(contact, settled)
    end

    def may_ask?(detail)
      state["refused"].exclude?(detail) && state.dig("ask_counts", detail).to_i < Ai::ReplyComposer::MAX_ASKS
    end
  end
end
