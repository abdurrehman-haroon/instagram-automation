# Who added each of the customer's details: { "phone_number" => "team", "city" => "bot" }. Details saved before this have
# no entry, because nobody noted it then.
class AddDetailsBy < ActiveRecord::Migration[8.1]
  def change
    add_column :instagram_contacts, :details_by, :jsonb, null: false, default: {}
  end
end
