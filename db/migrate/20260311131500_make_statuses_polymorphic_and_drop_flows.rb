class MakeStatusesPolymorphicAndDropFlows < ActiveRecord::Migration[8.0]
  def up
    return unless table_exists?(:statuses)

    add_column :statuses, :statusable_type, :string
    add_column :statuses, :statusable_id, :bigint

    account_id = ensure_owner_account_id!

    execute <<~SQL
      UPDATE statuses
      SET statusable_type = 'InstagramAccount',
          statusable_id = #{account_id}
      WHERE statusable_type IS NULL OR statusable_id IS NULL
    SQL

    change_column_null :statuses, :statusable_type, false
    change_column_null :statuses, :statusable_id, false

    add_index :statuses, [ :statusable_type, :statusable_id, :slug ], unique: true, name: "index_statuses_on_statusable_and_slug"
    add_index :statuses, [ :statusable_type, :statusable_id, :position ], name: "index_statuses_on_statusable_and_position"

    remove_index :statuses, [ :flow_id, :slug ] if index_exists?(:statuses, [ :flow_id, :slug ])
    remove_index :statuses, [ :flow_id, :position ] if index_exists?(:statuses, [ :flow_id, :position ])
    remove_index :statuses, :flow_id if index_exists?(:statuses, :flow_id)

    remove_reference :statuses, :flow, foreign_key: true if column_exists?(:statuses, :flow_id)

    drop_table :flows if table_exists?(:flows)
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Cannot restore flow-based statuses automatically"
  end

  private

  def ensure_owner_account_id!
    account_id = select_value("SELECT id FROM instagram_accounts ORDER BY id ASC LIMIT 1")
    return account_id if account_id.present?

    select_value(<<~SQL)
      INSERT INTO instagram_accounts (created_at, updated_at)
      VALUES (NOW(), NOW())
      RETURNING id
    SQL
  end
end
