require "pgvector"

module Assistant
  class KnowledgeIndexer
    def initialize(account:, embedding_client: Assistant::EmbeddingClient.new)
      @account = account
      @embedding_client = embedding_client
    end

    def call
      chunks = Assistant::KnowledgeChunkBuilder.new(account: account).call
      texts = chunks.map { |chunk| chunk.fetch(:content) }
      embeddings = embedding_client.embed(texts: texts)

      raise StandardError, "Embedding count mismatch while indexing knowledge chunks" unless embeddings.size == chunks.size

      InstagramAccountKnowledgeChunk.transaction do
        account.knowledge_chunks.delete_all
        rows = chunks.each_with_index.map do |chunk, index|
          {
            instagram_account_id: account.id,
            source_kind: chunk.fetch(:source_kind),
            source_key: chunk.fetch(:source_key),
            title: chunk.fetch(:title),
            content: chunk.fetch(:content),
            metadata: chunk.fetch(:metadata, {}),
            position: chunk.fetch(:position, index),
            embedding: Pgvector.encode(embeddings.fetch(index)),
            created_at: Time.current,
            updated_at: Time.current
          }
        end
        InstagramAccountKnowledgeChunk.insert_all!(rows) if rows.any?
      end

      account.knowledge_chunks.reload
    end

    def self.reindex_account!(account:)
      new(account: account).call
    end

    def self.reindex_all!
      InstagramAccount.find_each do |account|
        new(account: account).call
      end
    end

    private

    attr_reader :account, :embedding_client
  end
end
