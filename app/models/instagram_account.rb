class InstagramAccount < ApplicationRecord
  def self.singleton
    first_or_initialize
  end

  def connected?
    ig_user_id.present? && access_token.present?
  end
end
