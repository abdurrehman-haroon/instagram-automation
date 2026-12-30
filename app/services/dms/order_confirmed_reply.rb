module Dms
  # The turn that completes an order (the lead is ready and the team is emailed) ends the bot's part of the chat,
  # so it always gets this fixed reply instead of the AI's: the items, and that the team will contact them.
  # The AI sometimes asks one more question here, which nobody would then answer.
  class OrderConfirmedReply
    REPLIES = {
      "english" => "Thank you, your order is confirmed! ✅\n%{items}\nOur team will contact you shortly for payment and delivery. " \
        "You can send anything else here meanwhile.",
      "roman_urdu" => "Shukriya, aap ka order confirm ho gaya hai! ✅\n%{items}\nHamari team jald aap se payment aur delivery ke liye " \
        "rabta karegi. Is dauran kuch aur poochna ho to yahan bhej dein.",
      "urdu" => "شکریہ، آپ کا آرڈر کنفرم ہو گیا ہے! ✅\n%{items}\nہماری ٹیم جلد آپ سے ادائیگی اور ڈیلیوری کے لیے رابطہ کرے گی۔ " \
        "اس دوران کچھ اور پوچھنا ہو تو یہاں بھیج دیں۔"
    }.freeze

    def call(language:, items:)
      language = language.presence_in(REPLIES.keys) || "english"
      format(REPLIES.fetch(language), items: items.map { |item| "• #{line(item, language)}" }.join("\n")).gsub(/\n{2,}/, "\n")
    end

    private

    def line(item, language)
      [ ("#{item.quantity} ×" if item.quantity > 1), OrderCheck.item_name(item, language), ("(#{item.variant})" if item.variant.present?) ].compact.join(" ")
    end
  end
end
