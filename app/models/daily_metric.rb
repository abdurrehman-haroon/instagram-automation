class DailyMetric < ApplicationRecord
  validates :recorded_on, presence: true, uniqueness: true

  scope :recent, -> { order(recorded_on: :desc).limit(120) }
end
