class InstagramAccount < ApplicationRecord
  has_one :business_content, class_name: "InstagramAccountBusinessContent", dependent: :destroy
  has_many :knowledge_chunks, class_name: "InstagramAccountKnowledgeChunk", dependent: :destroy

  has_secure_password validations: false

  before_validation :normalize_email

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }, if: :password_auth_enabled?
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :password, presence: true, if: :password_required?

  def self.singleton
    first_or_initialize
  end

  def connected?
    ig_user_id.present? && access_token.present?
  end

  def connected_page?
    facebook_page_id.present? && page_access_token.present?
  end

  def handoff_email
    email.to_s.strip.presence
  end

  def token_expired?
    token_expires_at.present? && token_expires_at <= Time.current
  end

  def safe_connection_status
    return "not_connected" unless connected?
    return "token_expired" if token_expired?
    return "connected_with_page" if connected_page?

    "connected"
  end

  def password_auth_enabled?
    password_digest.present? || password.present? || password_confirmation.present?
  end

  private

  def password_required?
    password_digest.blank?
  end

  def normalize_email
    self.email = email.to_s.strip.downcase.presence
  end
end
