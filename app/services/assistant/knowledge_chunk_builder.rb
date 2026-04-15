module Assistant
  class KnowledgeChunkBuilder
    def initialize(account:)
      @account = account
      @business_content = account.business_content || InstagramAccountBusinessContent.new(instagram_account: account)
    end

    def call
      chunks = []
      chunks << profile_chunk if business_content.profile.present?
      chunks.concat(faq_chunks)
      chunks.concat(policy_chunks)
      chunks.compact
    end

    private

    attr_reader :account, :business_content

    def profile_chunk
      profile = business_content.profile.stringify_keys
      lines = [
        ("Business name: #{profile['company_name']}" if profile["company_name"].present?),
        ("Tone: #{profile['tone']}" if profile["tone"].present?),
        ("Description: #{profile['company_description']}" if profile["company_description"].present?),
        ("Sourcing model: #{profile['sourcing_model']}" if profile["sourcing_model"].present?),
        ("Fulfillment model: #{profile['fulfillment_model']}" if profile["fulfillment_model"].present?),
        ("Authenticity stance: #{profile['authenticity_stance']}" if profile["authenticity_stance"].present?),
        ("Allowed claims: #{Array(profile['allowed_claims']).join(', ')}" if Array(profile['allowed_claims']).any?),
        ("Disallowed claims: #{Array(profile['disallowed_claims']).join(', ')}" if Array(profile['disallowed_claims']).any?)
      ].compact

      return nil if lines.empty?

      {
        source_kind: "profile",
        source_key: "profile",
        title: "#{profile['company_name'].presence || 'Business'} profile",
        content: lines.join("\n"),
        metadata: {
          profile_fields: profile.keys.sort
        },
        position: 0
      }
    end

    def faq_chunks
      business_content.faq_entries.each_with_index.map do |entry, index|
        chunk_for_entry(source_kind: "faq", entry: entry, index: index)
      end
    end

    def policy_chunks
      business_content.policy_entries.each_with_index.map do |entry, index|
        chunk_for_entry(source_kind: "policy", entry: entry, index: index)
      end
    end

    def chunk_for_entry(source_kind:, entry:, index:)
      title = entry["title"].presence || "#{source_kind.titleize} #{index + 1}"
      {
        source_kind: source_kind,
        source_key: "#{index}-#{title.to_s.parameterize}".truncate(120, omission: ""),
        title: title,
        content: [
          ("Title: #{title}" if title.present?),
          ("Keywords: #{Array(entry['keywords']).join(', ')}" if Array(entry["keywords"]).any?),
          ("Answer: #{entry['answer']}" if entry["answer"].present?)
        ].compact.join("\n"),
        metadata: {
          keywords: Array(entry["keywords"]),
          title: title
        },
        position: index
      }
    end
  end
end
