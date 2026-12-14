class Disposition < ApplicationRecord
  belongs_to :status

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :status_id }
  validates :position, numericality: { only_integer: true }
  validates :is_active, inclusion: { in: [ true, false ] }

  scope :active, -> { where(is_active: true) }
end
