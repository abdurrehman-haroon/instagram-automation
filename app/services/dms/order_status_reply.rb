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
