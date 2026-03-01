class EnforceInstagramMessageEnumsAndDropText < ActiveRecord::Migration[8.0]
  ROLE_CONSTRAINT_NAME = "chk_instagram_messages_role_enum".freeze
  DIRECTION_CONSTRAINT_NAME = "chk_instagram_messages_direction_enum".freeze

  def up
    return unless table_exists?(:instagram_messages)

    sanitize_direction_values!
    sanitize_role_values!

    change_column_null :instagram_messages, :direction, false if column_exists?(:instagram_messages, :direction)
    change_column_null :instagram_messages, :role, false if column_exists?(:instagram_messages, :role)

    remove_column :instagram_messages, :text if column_exists?(:instagram_messages, :text)

    add_direction_constraint!
    add_role_constraint!
  end

  def down
    return unless table_exists?(:instagram_messages)

    add_column :instagram_messages, :text, :text unless column_exists?(:instagram_messages, :text)

    remove_check_constraint :instagram_messages, name: ROLE_CONSTRAINT_NAME if check_constraint_exists?(:instagram_messages, name: ROLE_CONSTRAINT_NAME)
    remove_check_constraint :instagram_messages, name: DIRECTION_CONSTRAINT_NAME if check_constraint_exists?(:instagram_messages, name: DIRECTION_CONSTRAINT_NAME)
  end

  private

  def sanitize_direction_values!
    return unless column_exists?(:instagram_messages, :direction)

    execute <<~SQL
      UPDATE instagram_messages
      SET direction = 'inbound'
      WHERE direction IS NULL
         OR direction NOT IN ('inbound', 'outbound')
    SQL
  end

  def sanitize_role_values!
    return unless column_exists?(:instagram_messages, :role)

    execute <<~SQL
      UPDATE instagram_messages
      SET role = CASE
        WHEN direction = 'outbound' THEN 'assistant'
        ELSE 'customer'
      END
      WHERE role IS NULL
         OR BTRIM(role) = ''
         OR role NOT IN ('customer', 'assistant', 'human', 'system')
    SQL
  end

  def add_direction_constraint!
    return if check_constraint_exists?(:instagram_messages, name: DIRECTION_CONSTRAINT_NAME)

    add_check_constraint :instagram_messages,
      "direction IN ('inbound', 'outbound')",
      name: DIRECTION_CONSTRAINT_NAME
  end

  def add_role_constraint!
    return if check_constraint_exists?(:instagram_messages, name: ROLE_CONSTRAINT_NAME)

    add_check_constraint :instagram_messages,
      "role IN ('customer', 'assistant', 'human', 'system')",
      name: ROLE_CONSTRAINT_NAME
  end
end

