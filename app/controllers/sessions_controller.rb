class SessionsController < ApplicationController
  skip_before_action :require_authentication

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
