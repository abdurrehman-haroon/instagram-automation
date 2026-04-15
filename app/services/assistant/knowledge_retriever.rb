require "pgvector"

module Assistant
  class KnowledgeRetriever
    DEFAULT_LIMIT = 5

    RetrievedChunk = Struct.new(
      :id,
      :source_kind,
      :source_key,
      :title,
      :content,
      :metadata,
      :position,
      :distance,
      keyword_init: true
    ) do
      def score
        return nil if distance.nil?

        (1.0 - distance.to_f).round(6)
      end
    end

    def initialize(account:, embedding_client: Assistant::EmbeddingClient.new, limit: DEFAULT_LIMIT)
      @account = account
      @embedding_client = embedding_client
      @limit = limit.to_i.positive? ? limit.to_i : DEFAULT_LIMIT
    end

    def call(query:)
      normalized_query = query.to_s.squish
      return fallback_chunks if normalized_query.blank?
      return fallback_chunks if account.knowledge_chunks.none?

      query_embedding = embedding_client.embed_one(text: normalized_query)
      encoded_vector = ActiveRecord::Base.connection.quote(Pgvector.encode(query_embedding))
      distance_sql = "instagram_account_knowledge_chunks.embedding <=> #{encoded_vector}::vector"

      account.knowledge_chunks
        .select("instagram_account_knowledge_chunks.*, #{distance_sql} AS distance")
        .order(Arel.sql("#{distance_sql} ASC, instagram_account_knowledge_chunks.position ASC, instagram_account_knowledge_chunks.id ASC"))
        .limit(limit)
        .map do |chunk|
          RetrievedChunk.new(
            id: chunk.id,
            source_kind: chunk.source_kind,
            source_key: chunk.source_key,
            title: chunk.title,
            content: chunk.content,
            metadata: chunk.metadata,
            position: chunk.position,
            distance: chunk.attributes["distance"]
          )
        end
    rescue StandardError => e
      Rails.logger.warn("KnowledgeRetriever failed for account_id=#{account.id}: #{e.class}: #{e.message}")
      fallback_chunks
    end

    private

    attr_reader :account, :embedding_client, :limit

    def fallback_chunks
      account.knowledge_chunks.ordered.limit(limit).map do |chunk|
        RetrievedChunk.new(
          id: chunk.id,
          source_kind: chunk.source_kind,
          source_key: chunk.source_key,
          title: chunk.title,
          content: chunk.content,
          metadata: chunk.metadata,
          position: chunk.position,
          distance: nil
        )
      end
    end
  end
end
