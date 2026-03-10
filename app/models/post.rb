class Post < ApplicationRecord
  validates :image_url, presence: true
  validates :scheduled_at, presence: true

  scope :recent, -> { order(created_at: :desc).limit(20) }
  scope :upcoming, -> { where(published_at: nil).order(scheduled_at: :asc) }

  def published?
    published_at.present?
  end

  def status
    return "Published" if published?
    return "Scheduled" if scheduled_at.present? && scheduled_at.future?

    "Pending"
  end
end
