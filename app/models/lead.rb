# One visit by a customer who asked about items. Its stage only goes up; the team is emailed once, when it is ready.
# When a handoff ends the lead is closed, and the customer's next message opens a new one.
class Lead < ApplicationRecord
  STAGES = %w[browsing interested contactable ready].freeze

  belongs_to :instagram_conversation
  belongs_to :instagram_contact
  has_many :customer_items, -> { order(:number) }, dependent: :nullify, inverse_of: :lead

  validates :stage, inclusion: { in: STAGES }

  scope :open, -> { where(closed_at: nil) }
  scope :closed, -> { where.not(closed_at: nil) }
  scope :newest_first, -> { order(updated_at: :desc, id: :desc) }

  def open?
    closed_at.nil?
  end

  def raise_stage!(new_stage)
    return if STAGES.index(new_stage) <= STAGES.index(stage)

    update!(stage: new_stage, ready_at: (Time.current if new_stage == "ready") || ready_at)
  end

  def close!
    update!(closed_at: Time.current) if open?
  end

  def wanted_items
    customer_items.select(&:wants?)
  end

  def next_item_number
    (customer_items.maximum(:number) || 0) + 1
  end
end
