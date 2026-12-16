# Creates the first admin login, once. After that, admins add the business's login on the admin pages.
class SetupController < ApplicationController
  skip_before_action :require_authentication
  before_action :redirect_if_configured

  def new
    @user = User.new
  end

  def create
    @user = User.new(setup_params.merge(role: "admin"))

    if @user.save
      login!(@user)
      redirect_to admin_root_path, notice: "Admin account setup complete."
    else
      flash.now[:alert] = @user.errors.full_messages.to_sentence
      render :new, status: :unprocessable_entity
    end
  end

  private

  def setup_params
    params.require(:user).permit(:email, :password, :password_confirmation)
  end

  def redirect_if_configured
    redirect_to login_path if User.admins.exists?
  end
end
