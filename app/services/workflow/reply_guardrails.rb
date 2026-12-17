module Workflow
  class ReplyGuardrails
    class BlankReplyError < StandardError; end

    AVAILABILITY_REPLACEMENT = "Our team will confirm if it is available.".freeze
    GUARANTEED_AUTHENTIC = /\b(?:100%|guaranteed)\s+(authentic|original|genuine)\b/i
    PRICE_CLAIM = /\b(?:price|rate)\s+(?:is|will be|=)\s*[^.?!]+/i
    # A sentence with one of these claims is replaced whole, because cutting out only the claim leaves broken text.
    UNSAFE_CLAIMS = [
      [ /\b(?:it'?s|it is|this is|item is|product is)\s+(?:available|in stock|instock)\b/i, AVAILABILITY_REPLACEMENT ],
      [ /\b(?:available|in stock|instock)\s+(?:now|hai|he)\b/i, AVAILABILITY_REPLACEMENT ],
      [ GUARANTEED_AUTHENTIC, "Our team can share the sourcing details.".freeze ],
      [ PRICE_CLAIM, "Our team will confirm the final price.".freeze ]
    ].freeze

    # "3-5 business days", "a few weeks", "24 hours", "2 se 3 din", "next day".
    COUNT = /(?:\d+|one|two|three|four|five|six|seven|eight|nine|ten|a few|few|a couple of|couple of|several|a|چند)/i
    UNIT = /(?:hours?|days?|weeks?|months?|ghant[ae]y?|din|haft[ae]y?|دن|ہفت[ہے]|گھنٹ[ہے])/i
    DURATION = /
      (?<![[:alnum:]\/_-])#{COUNT}(?:\s*(?:-|to|or|se|سے)\s*#{COUNT})?[\s-]*(?:business\s+|working\s+)?#{UNIT}(?![[:alnum:]])
      |\b(?:same|next)[\s-]day\b
    /ix
    TIMING_REPLACEMENT = "Our team will confirm the exact timing.".freeze
    MAX_LENGTH = 320

    # approved_text is what the business wrote about itself. Only times found there may be promised.
    def initialize(reply_text:, approved_text: "")
      @reply_text = reply_text.to_s
      @approved_text = approved_text.to_s
    end

    def call
      text = reply_text.strip
      raise BlankReplyError, "Reply text is blank" if text.blank?
      text = limit_questions(text)
      text = remove_unsafe_claims(text)
      text = remove_unapproved_times(text)
      text = text.gsub(/\s+/, " ").strip
      limit_length(text)
    end

    private

    attr_reader :approved_text, :reply_text

    # More than one question: the reply ends after the first one.
    def limit_questions(text)
      first_idx = text.index("?")
      return text unless first_idx

      second_idx = text.index("?", first_idx + 1)
      return text unless second_idx

      text[0..first_idx]
    end

    # Drops whole sentences from the end, so the customer never gets a reply cut off mid-sentence.
    def limit_length(text)
      return text if text.length <= MAX_LENGTH

      kept = ""
      sentences(text).each do |sentence|
        candidate = [ kept, sentence ].compact_blank.join(" ")
        break if candidate.length > MAX_LENGTH

        kept = candidate
      end
      kept.presence || text.truncate(MAX_LENGTH, separator: " ")
    end

    # A price may stay when its amount is one the business wrote, such as the price in one of its posts.
    # When the business says its items are authentic, "100% authentic" just loses the "100%".
    def remove_unsafe_claims(text)
      text = text.gsub(GUARANTEED_AUTHENTIC, '\1') if approved_text.match?(/\bauthentic\b/i)
      kept = []
      sentences(text).each do |sentence|
        replacement = nil
        UNSAFE_CLAIMS.each do |pattern, safe_text|
          next unless sentence.match?(pattern)
          next if pattern == PRICE_CLAIM && approved_amount?(sentence[pattern])

          replacement = safe_text
          break
        end

        if replacement.nil?
          kept << sentence
        elsif kept.exclude?(replacement)
          kept << replacement
        end
      end
      kept.join(" ")
    end

    def sentences(text)
      text.split(/(?<=[.?!؟۔])\s+/)
    end

    def approved_amount?(claim)
      amounts = amounts_in(claim)
      amounts.any? && (amounts - amounts_in(approved_text)).empty?
    end

    def amounts_in(text)
      text.scan(/\d[\d,]{2,}/).map { |amount| amount.delete(",") }
    end

    # Replaces the whole sentence, because cutting out only the number leaves broken text.
    def remove_unapproved_times(text)
      replaced = false
      kept = sentences(text).filter_map do |sentence|
        next sentence if (durations_in(sentence) - approved_durations).empty?
        next if replaced

        replaced = true
        TIMING_REPLACEMENT
      end
      kept.join(" ")
    end

    def approved_durations
      @approved_durations ||= durations_in(approved_text)
    end

    def durations_in(text)
      text.gsub(/[‐‑‒–—−]/, "-").scan(DURATION).map do |duration|
        duration.downcase.gsub(/\b(?:business|working)\b/, "").gsub(/\s*(?:-|\bto\b)\s*/, "-").squish
      end
    end
  end
end
