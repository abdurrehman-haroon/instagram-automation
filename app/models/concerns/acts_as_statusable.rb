module ActsAsStatusable
  extend ActiveSupport::Concern

  included do
    belongs_to :status
    belongs_to :disposition, optional: true
    has_many :status_transitions, as: :statusable, dependent: :destroy
    validates :status, presence: true
    validate :validate_disposition_pair
    validate :validate_required_disposition

    before_validation :clear_disposition_for_mismatched_status
    after_create_commit :log_initial_status_transition
    after_update_commit :log_status_transition_change
  end

  class_methods do
    def statuses
      Status.for_model(base_class.name)
    end

    def status_by_slug!(slug)
      statuses.find_by!(slug: slug.to_s)
    end

    def all_statuses
      statuses.order(:position, :id)
    end

    def all_dispositions
      Disposition.active
        .joins(:status)
        .merge(statuses)
        .order(Arel.sql("statuses.position ASC, statuses.id ASC, dispositions.position ASC, dispositions.id ASC"))
    end
  end

  private

  def clear_disposition_for_mismatched_status
    return unless will_save_change_to_status_id?
    return if disposition.blank?
    return if disposition.status_id == status_id

    self.disposition = nil
  end

  def validate_disposition_pair
    return if disposition.blank?
    return if status_id.blank?
    return if disposition.status_id == status_id

    errors.add(:disposition, "must belong to selected status")
  end

  def validate_required_disposition
    return if status.blank?
    return unless status.requires_disposition?
    return if disposition.present?

    errors.add(:disposition, "is required for the selected status")
  end

  def log_initial_status_transition
    return if status_id.blank?

    status_transitions.create!(
      from_status_id: nil,
      to_status_id: status_id,
      from_disposition_id: nil,
      to_disposition_id: disposition_id,
      notes: "initial_status"
    )
  end

  def log_status_transition_change
    return unless previous_changes.key?("status_id") || previous_changes.key?("disposition_id")

    status_change = previous_changes["status_id"] || [ status_id, status_id ]
    disposition_change = previous_changes["disposition_id"] || [ disposition_id, disposition_id ]

    status_transitions.create!(
      from_status_id: status_change.first,
      to_status_id: status_change.last,
      from_disposition_id: disposition_change.first,
      to_disposition_id: disposition_change.last,
      notes: "status_or_disposition_updated"
    )
  end
end
