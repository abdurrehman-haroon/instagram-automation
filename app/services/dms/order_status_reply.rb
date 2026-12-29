module Dms
  # A customer asking about an order they already placed gets a short fixed reply, and the chat goes to the
  # team, who know the order. The bot never asks them for their number again or treats them as a new lead.
  class OrderStatusReply
    REASON = "order_status".freeze
    REPLIES = {
      "english" => "Thanks for checking in! Our team will look at your order and update you here shortly.",
      "roman_urdu" => "Shukriya! Hamari team aap ka order check kar ke jald yahan update kar degi.",
      "urdu" => "شکریہ! ہماری ٹیم آپ کا آرڈر چیک کر کے جلد یہاں آپ کو بتا دے گی۔"
    }.freeze
    # A message that is only "update?", "any update?" or "order status" asks about an order they already placed.
    # It is caught without the AI, which once answered a bare "update?" as a new sale.
    ASKED = /\A(?:any|koi|kya|order|my\s+order|mera\s+order|meray\s+order\s+ka)?\s*(?:update|updates|status|tracking)
      (?:\s+(?:please|plz|pls|hai|hy|he|hain|do|dein|batain|batayen|bata\s+dein|kab\s+tak|on\s+my\s+order))?\z/ix

    # Longer questions about a parcel on its way, such as "still waiting for my order" or "have you shipped the bag?".
    PARCEL = /(?:order|parcel|package|delivery|shipment|items?|saman)/
    ABOUT_A_PARCEL = /
      \bwaiting\s+(?:for|on)\s+(?:(?:my|the|an|any|your)\s+)?(?:update|#{PARCEL})\b|
      \bwhere\s+(?:is|are|s)\s+my\s+#{PARCEL}\b|
      \b(?:when|what\s+time)\b.*\bmy\s+#{PARCEL}\b|
      \b(?:did|have|has)\s+(?:you|u|it|they|my\s+#{PARCEL})\b.*\b(?:dispatch|dispatched|ship|shipped|sent)\b|
      \b(?:not|havent|haven\s+t|didnt|didn\s+t)\s+(?:yet\s+)?(?:received?|got|get|gotten)\s+my\s+#{PARCEL}\b|
      \b(?:mera|meri|mere|meray)\s+#{PARCEL}\b.*\b(?:kab|kahan|kidhar|nahi|nahin|abhi\s+tak)\b
    /x
    # Someone still deciding, who asks how long an order would take.
    NOT_ORDERED_YET = /\b(?:if|agar|want|chahiye|chahta|chahti|price|cost)\b/

    def self.asked?(text)
      words = text.to_s.downcase.gsub(/[^\p{L}\p{N}\s]/, " ").squish
      return true if words.match?(ASKED)

      words.match?(ABOUT_A_PARCEL) && !words.match?(NOT_ORDERED_YET)
    end

    def call(language:)
      language = language.presence_in(REPLIES.keys) || "english"
      {
        "reply_text" => REPLIES.fetch(language),
        "facts" => Ai::OutputValidator.neutral_facts(language).merge("existing_order" => true),
        "llm_metadata" => { "order_status" => true }
      }
    end
  end
end
