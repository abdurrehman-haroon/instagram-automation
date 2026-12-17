# Details saved from an earlier visit are used again only once the customer confirms them in this visit.
class ConfirmSavedDetails < ActiveRecord::Migration[8.1]
  OLD_ASKABLE = %w[product more_items phone city address].freeze
  NEW_ASKABLE = (OLD_ASKABLE + %w[confirm]).freeze

  def up
    add_column :leads, :confirmed_details, :string, array: true, null: false, default: []
    # An open lead's saved details were given in its visit.
    execute <<~SQL
      UPDATE leads SET confirmed_details = ARRAY_REMOVE(ARRAY[
        CASE WHEN c.phone_number IS NOT NULL AND c.phone_number <> '' THEN 'phone' END,
        CASE WHEN c.city IS NOT NULL AND c.city <> '' THEN 'city' END,
        CASE WHEN c.address IS NOT NULL AND c.address <> '' THEN 'address' END
      ]::varchar[], NULL)
      FROM instagram_contacts c
      WHERE c.id = leads.instagram_contact_id AND leads.closed_at IS NULL
    SQL
    replace_last_asked_check(NEW_ASKABLE)
    # "Other city" asks them to type it, without the AI and without the city buttons again.
    execute "UPDATE dm_quick_replies SET action = 'type_city' WHERE moment = 'ask_city' AND action = 'ask_ai'"
  end

  def down
    execute "UPDATE dm_quick_replies SET action = 'ask_ai' WHERE action = 'type_city'"
    execute "DELETE FROM dm_quick_replies WHERE moment = 'confirm_details'"
    execute "UPDATE instagram_conversations SET last_asked = NULL WHERE last_asked = 'confirm'"
    replace_last_asked_check(OLD_ASKABLE)
    remove_column :leads, :confirmed_details
  end

  private

  def replace_last_asked_check(values)
    remove_check_constraint :instagram_conversations, name: "instagram_conversations_last_asked"
    add_check_constraint :instagram_conversations, "last_asked IN (#{values.map { |value| connection.quote(value) }.join(", ")})",
      name: "instagram_conversations_last_asked"
  end
end
