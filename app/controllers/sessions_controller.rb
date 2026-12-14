class SessionsController < ApplicationController
  MAX_ATTEMPTS = 10
  # Counted in memory, so each web process keeps its own count and a restart clears it.
  ATTEMPTS = ActiveSupport::Cache::MemoryStore.new

  skip_before_action :require_authentication
  rate_limit to: MAX_ATTEMPTS, within: 5.minutes, only: :create, store: ATTEMPTS, with: -> {
    flash.now[:alert] = "Too many sign-in attempts. Try again in 5 minutes."
    render :new, status: :too_many_requests
  }

  def new
    redirect_to root_path if logged_in?
  end

  def create
    account = InstagramAccount.singleton
    authenticated = account.email.to_s.downcase == session_params[:email].to_s.downcase && account.authenticate(session_params[:password])

    if authenticated
      login!(account)
      redirect_to root_path, notice: "Signed in successfully."
    else
      flash.now[:alert] = "Invalid email or password."
      render :new, status: :unprocessable_entity
    end
  end

  def destroy
    logout!
    redirect_to login_path, notice: "Signed out successfully."
  end

  private

  def session_params
    params.permit(:email, :password)
  end
end
