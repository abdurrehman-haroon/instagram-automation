class BusinessContext < ApplicationRecord
  belongs_to :instagram_account, optional: true

  validates :page_account_id, presence: true, uniqueness: true
  validates :tone_of_voice, presence: true

  scope :active, -> { where(active: true) }

  def self.for(page_account_id:, instagram_account:)
    active.find_by(page_account_id: page_account_id) ||
      active.find_by(instagram_account_id: instagram_account.id) ||
      new(
        page_account_id: page_account_id.presence || instagram_account.ig_user_id.to_s,
        instagram_account: instagram_account,
        tone_of_voice: "concise,friendly,sales",
        company_description: "Assist customers with product details and qualification."
      )
  end
end
