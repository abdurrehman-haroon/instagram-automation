# Logins move off instagram_accounts into their own table, so the people running the app (admin) and the business
# (owner) each have one. The current login becomes the first admin. instagram_accounts.email stays: alerts go there.
class CreateUsers < ActiveRecord::Migration[8.1]
  def up
    create_table :users do |t|
      t.string :email, null: false
      t.string :password_digest, null: false
      t.string :role, null: false
      t.timestamps
    end
    add_index :users, "lower(email)", unique: true, name: "index_users_on_lower_email"
    add_check_constraint :users, "role IN ('admin', 'owner')", name: "users_role"

    execute <<~SQL
      INSERT INTO users (email, password_digest, role, created_at, updated_at)
      SELECT email, password_digest, 'admin', NOW(), NOW()
      FROM instagram_accounts
      WHERE email IS NOT NULL AND password_digest IS NOT NULL
      ORDER BY id
      LIMIT 1
    SQL
  end

  def down
    drop_table :users
  end
end
