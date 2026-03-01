class StatusTransition < ApplicationRecord
  belongs_to :statusable, polymorphic: true
  belongs_to :from_status, class_name: "Status", optional: true
  belongs_to :to_status, class_name: "Status"
  belongs_to :from_disposition, class_name: "Disposition", optional: true
  belongs_to :to_disposition, class_name: "Disposition", optional: true

  validates :to_status, presence: true

  before_update :prevent_mutation
  before_destroy :prevent_mutation

  private

  def prevent_mutation
    errors.add(:base, "status transitions are immutable")
    throw(:abort)
  end
end
