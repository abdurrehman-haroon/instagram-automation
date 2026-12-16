module Dms
  # A customer who asks for a person gets one fixed reply in their language, and the chat goes to the team.
  # Clear phrases are caught here without the AI, so this works even when the AI reply limit is reached.
  # The AI reports wants_human for any other wording, and gets the same reply.
  class PersonRequest
    REASON = "user_requested_human".freeze
    # Whole phrases only. Single words such as "support", "admin" or "help chahiye" turn up in ordinary
    # questions ("size ki help chahiye") and would pause the bot for no reason.
    PHRASES = [
      "real person", "talk to a person", "speak to a person", "speak with a person", "talk to a human",
      "speak to a human", "speak with a human", "talk to someone", "speak to someone", "speak with someone",
      "human agent", "live agent", "customer service",
      "kisi bande se baat", "kisi banday se baat", "bande se baat", "banday se baat", "insaan se baat",
      "kisi insaan se baat", "insan se baat", "kisi insan se baat", "admin se baat", "agent se baat", "support se baat", "team se baat",
      "person se baat", "real banda", "asli banda",
      "کسی بندے سے بات", "انسان سے بات", "ٹیم سے بات"
    ].freeze
    REPLIES = {
      "english" => "Sure! I’ve passed this chat to our team, and a person will reply to you here soon.",
      "roman_urdu" => "Ji zaroor! Yeh chat hamari team ko bhej di hai, koi team member jald yahan aap ko reply karega.",
      "urdu" => "جی ضرور! یہ چیٹ ہماری ٹیم کو بھیج دی گئی ہے، کوئی ٹیم ممبر جلد یہاں آپ کو جواب دے گا۔"
    }.freeze

    def self.asked?(text)
      text = text.to_s.downcase.squish
      return false if text.blank?

      PHRASES.any? do |phrase|
        # Latin phrases must stand as whole words, so "real personal" is not "real person".
        phrase.ascii_only? ? text.match?(/(?<![a-z0-9])#{Regexp.escape(phrase)}(?![a-z0-9])/) : text.include?(phrase)
      end
    end

    def call(language:)
      language = language.presence_in(REPLIES.keys) || "english"
      {
        "reply_text" => REPLIES.fetch(language),
        "facts" => Ai::OutputValidator.neutral_facts(language).merge("wants_human" => true),
        "llm_metadata" => { "person_request" => true }
      }
    end
  end
end
