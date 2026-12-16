class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  before_action :require_authentication

  helper_method :current_account, :logged_in?

  private

  def require_authentication
    return if logged_in?

    # Before the first admin exists, setup creates one.
    first_page = InstagramAccount.singleton.password_digest.present? ? login_path : new_setup_path
    redirect_to first_page, alert: "Please sign in to continue."
  end

  def current_account
    return @current_account if defined?(@current_account)

    @current_account = InstagramAccount.find_by(id: session[:instagram_account_id])
  end

  def logged_in?
    current_account.present?
  end

  def login!(account)
    session[:instagram_account_id] = account.id
    @current_account = account
  end

  def logout!
    session.delete(:instagram_account_id)
    @current_account = nil
  end

  def connection_flash(subscribed)
    return { notice: "Instagram account connected" } if subscribed

    { alert: "Instagram is connected, but Meta did not accept the webhook subscription, so new messages may not arrive. Check the webhook setup in the Meta dashboard, then reconnect." }
  end
end
