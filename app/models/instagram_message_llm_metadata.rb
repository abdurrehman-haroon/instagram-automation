class InstagramMessageLlmMetadata < ApplicationRecord
  include HasExternalLogPayload

  belongs_to :instagram_message

  validates :instagram_message_id, uniqueness: true
end
