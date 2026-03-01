module ActsAsStatusable
  extend ActiveSupport::Concern

  included do
    belongs_to :status
    belongs_to :disposition, optional: true
    has_many :status_transitions, as: :statusable, dependent: :destroy

    before_validation :assign_default_status_from_catalog, on: :create
    validates :status, presence: true
    validate :validate_disposition_pair
    validate :validate_required_disposition
    validate :prevent_direct_status_update, on: :update

    before_validation :clear_disposition_for_mismatched_status
  end

  class_methods do
    def statuses
      Status.for_model(base_class.name)
    end

    def status_by_slug!(slug)
      statuses.find_by!(slug: slug.to_s)
    end
  end

  private

  def assign_default_status_from_catalog
    return if status.present?
    default_slug = default_status_slug_for_statusable.to_s
    return if default_slug.blank?

    owner = status_catalog_owner_for_statusable
    ensure_status_catalog_for_statusable!(owner)
    self.status = Status.fetch_for_owner!(owner: owner, slug: default_slug)

    return unless status.requires_disposition?
    return if disposition.present?

    fallback_slug = default_disposition_slug_for_statusable(status).to_s
    self.disposition = if fallback_slug.present?
      status.dispositions.active.find_by(slug: fallback_slug) || status.dispositions.active.first
    else
      status.dispositions.active.first
    end
  end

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

  def prevent_direct_status_update
    return unless will_save_change_to_status_id? || will_save_change_to_disposition_id?
    return if Workflow::DirectStatusUpdateGuard.allowed?

    errors.add(:base, "Use Workflow::StatusTransitionService for status/disposition changes")
  end

  def default_status_slug_for_statusable
    nil
  end

  def default_disposition_slug_for_statusable(_status)
    nil
  end

  def status_catalog_owner_for_statusable
    self
  end

  def ensure_status_catalog_for_statusable!(_owner)
    nil
  end
end
