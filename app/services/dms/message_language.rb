module Dms
  # Works out the customer's language from their words, so a reply can't drift into another language.
  # nil when the words don't tell: the AI then decides from the whole chat.
  module MessageLanguage
    URDU_SCRIPT = /\p{Arabic}/
    ROMAN_URDU_WORDS = /\b(hai|hain|kya|kia|chahiye|chahye|kitne|kitna|kitni|ka|ki|ke|mujhe|aap|ap|krdo|karein|karna|batao|bata|milega|kab|kahan|nahi|nhi|haan|jee|bhai|theek|acha|kaise|kese)\b/i
    ENGLISH_WORDS = /\b(what|how|do|does|you|your|is|are|the|my|where|when|can|have|please|price|much|want|need|i)\b/i

    def self.guess(text)
      return nil if text.blank?
      return "urdu" if text.match?(URDU_SCRIPT)
      return "roman_urdu" if text.match?(ROMAN_URDU_WORDS)

      "english" if text.match?(ENGLISH_WORDS)
    end
  end
end
