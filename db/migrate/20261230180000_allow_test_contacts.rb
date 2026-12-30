# The team's own test chats: answered like a customer, but not counted.
class AllowTestContacts < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :instagram_contacts, "kind IN ('customer', 'personal')", name: "instagram_contacts_kind"
    add_check_constraint :instagram_contacts, "kind IN ('customer', 'personal', 'test')", name: "instagram_contacts_kind"
  end
end
