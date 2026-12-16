# A login. Admins run the app and see /admin; the business's owner login sees only the business's own pages.
# There is one business for now, so one owner login.
class User < ApplicationRecord
  ROLES = %w[admin owner].freeze

  has_secure_password

  normalizes :email, with: ->(email) { email.strip.downcase }

  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }, uniqueness: { case_sensitive: false }
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :role, inclusion: { in: ROLES }

  scope :admins, -> { where(role: "admin") }
  scope :owners, -> { where(role: "owner") }

  def admin?
    role == "admin"
  end

  # Where this login lands after signing in.
  def home_path
    admin? ? "/admin" : "/"
  end
end
