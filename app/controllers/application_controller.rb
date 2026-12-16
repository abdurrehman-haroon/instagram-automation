class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  before_action :require_authentication

  helper_method :current_user, :current_account, :logged_in?

  private

  def require_authentication
    return if logged_in?

    # Before the first admin exists, setup creates one.
    first_page = User.admins.exists? ? login_path : new_setup_path
    redirect_to first_page, alert: "Please sign in to continue."
  end

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = User.find_by(id: session[:user_id])
  end

  # The one connected Instagram account.
  def current_account
    InstagramAccount.singleton
  end

  def logged_in?
    current_user.present?
  end

  def login!(user)
    reset_session
    session[:user_id] = user.id
    @current_user = user
  end

  def logout!
    reset_session
    @current_user = nil
  end

  def connection_flash(subscribed)
    return { notice: "Instagram account connected" } if subscribed

    { alert: "Instagram is connected, but Meta did not accept the webhook subscription, so new messages may not arrive. Check the webhook setup in the Meta dashboard, then reconnect." }
  end
end
