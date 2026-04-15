require "pgvector"

class InstagramAccountKnowledgeChunk < ApplicationRecord
  SOURCE_KINDS = %w[profile faq policy].freeze

  belongs_to :instagram_account

  validates :source_kind, presence: true, inclusion: { in: SOURCE_KINDS }
  validates :source_key, :title, :content, :embedding, presence: true

  scope :ordered, -> { order(:source_kind, :position, :id) }

  def metadata
    value = self[:metadata]
    value.is_a?(Hash) ? value : {}
  end

  def embedding
    value = self[:embedding]
    return value if value.is_a?(Array) || value.nil?

    Pgvector.decode(value)
  end

  def embedding=(value)
    encoded = value.is_a?(String) || value.nil? ? value : Pgvector.encode(value)
    super(encoded)
  end
end
