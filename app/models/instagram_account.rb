class InstagramAccount < ApplicationRecord
  has_one :business_content, class_name: "InstagramAccountBusinessContent", dependent: :destroy
  has_many :knowledge_chunks, class_name: "InstagramAccountKnowledgeChunk", dependent: :destroy

  WEBHOOK_FIELDS = %w[messages messaging_postbacks message_reactions comments].freeze

  encrypts :access_token, :page_access_token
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

  # Connected before the move to Unified Login. Keeps working through its Page token until reconnected.
  def legacy_connection?
    page_access_token.present?
  end

  def messaging_access_token
    page_access_token.presence || access_token
  end

  # A Unified Login token belongs to a system user, so /me would not be the Instagram account.
  def messages_path
    legacy_connection? ? "/me/messages" : "/#{ig_user_id}/messages"
  end

  # Erases the Meta connection but keeps the admin login.
  def disconnect!
    assign_attributes(
      ig_user_id: nil, facebook_page_id: nil, meta_user_id: nil,
      access_token: nil, page_access_token: nil, token_expires_at: nil,
      connection_error: nil, connection_alerted_at: nil
    )
    save!(validate: false)
  end

  def handoff_email
    email.to_s.strip.presence
  end

  def token_expired?
    token_expires_at.present? && token_expires_at <= Time.current
  end

  def token_expiring_soon?
    token_expires_at.present? && token_expires_at.between?(Time.current, 7.days.from_now)
  end

  # Shown as a dashboard banner. An expiry date in the past is not enough on its own, because Meta may
  # have extended the token; CheckConnectionJob settles that by asking Meta.
  def connection_warning
    return unless connected?
    return "Instagram has stopped accepting the app's access, so customers may not be getting replies." if connection_error.present?

    return "The Instagram connection expires on #{token_expires_at.to_fs(:long)}." if token_expiring_soon?

    "This app has moved to signing in with Instagram. Reconnect to finish the move. Until then it uses your old Facebook connection." if legacy_connection?
  end

  def safe_connection_status
    return "not_connected" unless connected?
    return "token_expired" if token_expired?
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
