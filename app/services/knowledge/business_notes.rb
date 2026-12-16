module Knowledge
  # Everything the AI may say about the business, taken straight from Business Content.
  # All of it goes into the prompt, so keep the entries short and few.
  class BusinessNotes
    Note = Struct.new(:source_kind, :title, :content, keyword_init: true)

    PROFILE_LINES = {
      "company_name" => "Business name",
      "tone" => "Tone",
      "company_description" => "Description",
      "sourcing_model" => "Sourcing model",
      "fulfillment_model" => "Fulfillment model",
      "authenticity_stance" => "Authenticity stance",
      "allowed_claims" => "Allowed claims",
      "disallowed_claims" => "Disallowed claims"
    }.freeze

    def initialize(business_content:)
      @business_content = business_content
    end

    def call
      notes = []
      notes << profile_note if profile_note
      notes += entry_notes("faq", business_content.faq_entries)
      notes += entry_notes("policy", business_content.policy_entries)
      notes
    end

    private

    attr_reader :business_content

    def profile_note
      profile = business_content.profile
      lines = PROFILE_LINES.filter_map do |key, label|
        value = Array(profile[key]).compact_blank.join(", ")
        "#{label}: #{value}" if value.present?
      end
      return if lines.empty?

      Note.new(source_kind: "profile", title: "#{profile["company_name"].presence || "Business"} profile", content: lines.join("\n"))
    end

    def entry_notes(source_kind, entries)
      entries.filter_map do |entry|
        next if entry["answer"].blank?

        keywords = Array(entry["keywords"]).compact_blank.join(", ")
        content = "Answer: #{entry["answer"]}"
        content = "Keywords: #{keywords}\n#{content}" if keywords.present?
        Note.new(source_kind: source_kind, title: entry["title"].presence || source_kind.titleize, content: content)
      end
    end
  end
end
