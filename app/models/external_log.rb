class ExternalLog < ApplicationRecord
  belongs_to :loggable, polymorphic: true

  validates :loggable_type, presence: true
  validates :loggable_id, presence: true
end
