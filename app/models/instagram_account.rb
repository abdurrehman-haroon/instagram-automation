class InstagramAccount < ApplicationRecord
  has_many :instagram_contacts, dependent: :destroy
  has_many :instagram_conversations, dependent: :destroy
  has_many :instagram_messages, dependent: :destroy
  has_many :business_contexts, dependent: :nullify

  def self.singleton
    first_or_initialize
  end

  def connected?
    ig_user_id.present? && access_token.present?
  end
end
