module Admin
  # Logins: the admins who run the app, and the business's own login (one per business for now).
  class UsersController < BaseController
    before_action :set_user, only: %i[edit update destroy]

    def index
      @users = User.order(:role, :email)
    end

    def new
      @user = User.new(role: User.owners.exists? ? "admin" : "owner")
    end

    def create
      @user = User.new(user_params)
      if @user.save
        redirect_to admin_users_path, notice: "Login added."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    # A blank password keeps the current one.
    def update
      attributes = user_params
      attributes = attributes.except(:password, :password_confirmation) if attributes[:password].blank?
      if @user.update(attributes)
        redirect_to admin_users_path, notice: "Login saved."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      if @user == current_user
        redirect_to admin_users_path, alert: "You can't delete your own login."
      else
        @user.destroy!
        redirect_to admin_users_path, notice: "Login deleted."
      end
    end

    private

    def set_user
      @user = User.find(params[:id])
    end

    def user_params
      params.require(:user).permit(:email, :role, :password, :password_confirmation)
    end
  end
end
