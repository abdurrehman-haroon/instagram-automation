class DataDeletionRequest < ApplicationRecord
  has_secure_token :confirmation_code

  validates :meta_user_id, presence: true

  # Disconnects the account when the requester is the person who connected it.
  # Conversation history is left for the business to review, because it holds other people's data.
  def self.receive!(meta_user_id:)
    transaction do
      account = InstagramAccount.find_by(meta_user_id: meta_user_id)
      account&.disconnect!
      create!(meta_user_id: meta_user_id, account_disconnected: account.present?)
    end
  end
end
