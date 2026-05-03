class SetupController < ApplicationController
  skip_before_action :require_authentication
  before_action :redirect_if_configured

  def new
    @account = InstagramAccount.singleton
  end

  def create
    @account = InstagramAccount.singleton
    @account.assign_attributes(setup_params)

    if @account.save
      login!(@account)
      redirect_to root_path, notice: "Admin account setup complete."
    else
      flash.now[:alert] = @account.errors.full_messages.to_sentence
      render :new, status: :unprocessable_entity
    end
  end

  private

  def setup_params
    params.require(:instagram_account).permit(:email, :password, :password_confirmation)
  end

  def redirect_if_configured
    return unless InstagramAccount.singleton.password_digest.present?

    redirect_to login_path
  end
end
