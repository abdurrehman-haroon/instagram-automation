module Dms
  # Fixed replies for messages the AI handles badly on its own, by the topic it reports:
  # - browsing: what we sell, best sellers or "show me options". The AI made up products, so it points to our posts.
  # - pictures: only a person can send pictures of an item, so the chat goes to the team. With no item yet, as browsing.
  # - off_topic: anything unrelated to the shop, such as "what's 1-1?", is steered back to ordering.
  # - frustrated: an upset customer goes to the team instead of getting more apologies from the bot.
  class TopicReply
    REPLIES = {
      "browsing" => {
        "english" => "Our in-stock items are in our posts and highlights on @faradini.pakistan 🛍️ We can also order almost " \
          "anything from UK websites: just send a link or a screenshot.",
        "roman_urdu" => "Hamare in-stock items @faradini.pakistan ki posts aur highlights mein hain 🛍️ Hum UK websites se " \
          "bhi taqreeban har cheez mangwa sakte hain: bas link ya screenshot bhej dein.",
        "urdu" => "ہمارے اِن اسٹاک آئٹمز @faradini.pakistan کی پوسٹس اور ہائی لائٹس میں ہیں 🛍️ ہم یوکے کی ویب سائٹس سے بھی " \
          "تقریباً ہر چیز منگوا سکتے ہیں: بس لنک یا اسکرین شاٹ بھیج دیں۔"
      },
      "pictures" => {
        "english" => "Sure! I’ve asked our team to send you pictures of it, and they’ll reply to you here soon.",
        "roman_urdu" => "Ji zaroor! Maine team ko is ki pictures bhejne ka keh diya hai, woh jald yahan aap ko reply karenge.",
        "urdu" => "جی ضرور! میں نے ٹیم کو اس کی تصویریں بھیجنے کا کہہ دیا ہے، وہ جلد یہاں آپ کو جواب دیں گے۔"
      },
      "off_topic" => {
        "english" => "I can only help with Faradini orders 🙂 Send a link or a post you like, and I’ll help you order it.",
        "roman_urdu" => "Main sirf Faradini ke orders mein madad kar sakta hoon 🙂 Koi link ya post bhejein jo aap ko pasand ho, " \
          "main order karne mein madad karunga.",
        "urdu" => "میں صرف Faradini کے آرڈرز میں مدد کر سکتا ہوں 🙂 کوئی لنک یا پوسٹ بھیجیں جو آپ کو پسند ہو، میں آرڈر کرنے میں مدد کروں گا۔"
      },
      "frustrated" => {
        "english" => "Sorry about that! I’ve passed this chat to our team, and a person will reply to you here soon.",
        "roman_urdu" => "Maazrat! Yeh chat hamari team ko bhej di hai, koi team member jald yahan aap ko reply karega.",
        "urdu" => "معذرت! یہ چیٹ ہماری ٹیم کو بھیج دی گئی ہے، کوئی ٹیم ممبر جلد یہاں آپ کو جواب دے گا۔"
      }
    }.freeze
    # These topics pause the bot and email the team, by handoff reason.
    HANDOFF_REASONS = { "pictures" => "pictures_requested", "frustrated" => "customer_frustrated" }.freeze
    # These are not about buying a particular item: no lead, buttons or follow-up.
    NOT_A_LEAD = %w[browsing off_topic].freeze
    # Anger at the bot, caught in code too because the AI often misses it.
    FRUSTRATION = /
      \b(?:useless|stupid|dumb|idiot|bullshit|wtf|stfu|fk|fuck\w*|shit|pathetic|rubbish|nonsense|bakwas|bekaar|bekar|ghatiya|pagal)\b
      |\b(?:same\s+(?:answer|reply|thing)|not\s+help(?:ing|ful)|never\s+help|don['’]?t\s+help|no\s+help)\b|بکواس|بیکار
    /ix

    PICTURE_WORDS = /\b(?:pics?|pictures?|photos?|images?|videos?|tasveer\w*|tasweer\w*)\b|تصویر|تصاویر/i
    # "Send more pictures", "real pics please", "iski tasveer bhejein". Not about a photo of their own ("I'll send a photo").
    PICTURE_REQUEST = /
      \b(?:send|share|show|more|real|actual|live|see|want|need)\b[^.?!]*(?:#{PICTURE_WORDS.source})
      |(?:#{PICTURE_WORDS.source})\s*(?:please|plz|pls|bhej\w*|dikha\w*|chahiye|mil\s+sakti)
      |\A\s*(?:#{PICTURE_WORDS.source})\s*\??\s*\z
    /ix
    OWN_PHOTO = /\b(?:I|I['’]?ll|I\s+will|I['’]?m|I\s+am|here|this\s+is|attached)\b[^.?!]*\b(?:send|sent|sending|share|shared|attach\w*|is|are)\b/i

    def self.frustrated?(text)
      text.to_s.match?(FRUSTRATION)
    end

    def self.pictures_asked?(text)
      text.to_s.match?(PICTURE_REQUEST) && !text.to_s.match?(OWN_PHOTO)
    end

    # has_item: whether the chat has an item they could want pictures of.
    def call(topic:, language:, has_item:)
      topic = "browsing" if topic == "pictures" && !has_item
      language = language.presence_in(REPLIES.fetch(topic).keys) || "english"
      {
        "reply_text" => REPLIES.fetch(topic).fetch(language),
        "facts" => Ai::OutputValidator.neutral_facts(language).merge("topic" => topic),
        "llm_metadata" => { "topic_reply" => topic }
      }
    end
  end
end
