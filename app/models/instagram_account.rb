class InstagramAccount < ApplicationRecord
  has_one :business_content, class_name: "InstagramAccountBusinessContent", dependent: :destroy
  has_many :knowledge_chunks, class_name: "InstagramAccountKnowledgeChunk", dependent: :destroy
  has_many :instagram_account_checkpoint_flows, dependent: :destroy

  def self.singleton
    first_or_initialize
  end

  def connected?
    ig_user_id.present? && access_token.present?
  end

  def active_checkpoint_flow
    instagram_account_checkpoint_flows.active.order(updated_at: :desc).first
  end
end
