class Disposition < ApplicationRecord
  belongs_to :status
  has_many :status_transitions_as_from, class_name: "StatusTransition", foreign_key: :from_disposition_id, dependent: :restrict_with_exception, inverse_of: :from_disposition
  has_many :status_transitions_as_to, class_name: "StatusTransition", foreign_key: :to_disposition_id, dependent: :restrict_with_exception, inverse_of: :to_disposition

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: :status_id }
  validates :position, numericality: { only_integer: true }
  validates :is_active, inclusion: { in: [true, false] }

  scope :active, -> { where(is_active: true) }
end
