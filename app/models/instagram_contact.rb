class InstagramContact < ApplicationRecord
  belongs_to :instagram_account
  has_many :instagram_conversations, dependent: :destroy
  has_many :instagram_messages, dependent: :destroy

  validates :ig_scoped_user_id, presence: true, uniqueness: { scope: :instagram_account_id }

  scope :recent_first, -> { order(last_seen_at: :desc, updated_at: :desc) }

  def display_name
    username.presence || name.presence || ig_scoped_user_id
  end
end
