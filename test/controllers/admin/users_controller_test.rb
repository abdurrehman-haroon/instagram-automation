require "test_helper"

class Admin::UsersControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_account }

  test "an admin adds the business login, changes its password, and deletes it" do
    post admin_users_path, params: { user: { email: "shop@example.com", role: "owner", password: "shop-password", password_confirmation: "shop-password" } }
    assert_redirected_to admin_users_path
    user = User.find_by!(email: "shop@example.com")
    assert_not user.admin?

    patch admin_user_path(user), params: { user: { email: "shop@example.com", role: "owner", password: "", password_confirmation: "" } }
    assert user.reload.authenticate("shop-password"), "a blank password keeps the old one"

    patch admin_user_path(user), params: { user: { email: "shop@example.com", role: "owner", password: "new-password", password_confirmation: "new-password" } }
    assert user.reload.authenticate("new-password")

    delete admin_user_path(user)
    assert_not User.exists?(user.id)
  end

  test "an admin can't delete their own login" do
    delete admin_user_path(admin_user)
    assert User.exists?(admin_user.id)
  end
end
