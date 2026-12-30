# Friends and family of the owner write to the same account. kind is what the team said about someone; maybe_personal_at is
# when a chat last looked personal, until the team says.
class AddKindToInstagramContacts < ActiveRecord::Migration[8.1]
  def change
    add_column :instagram_contacts, :kind, :string
    add_column :instagram_contacts, :maybe_personal_at, :datetime
    add_check_constraint :instagram_contacts, "kind IN ('customer', 'personal')", name: "instagram_contacts_kind"
  end
end
