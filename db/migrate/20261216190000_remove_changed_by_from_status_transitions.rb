# Nothing ever recorded who changed a status, so the column was always empty.
class RemoveChangedByFromStatusTransitions < ActiveRecord::Migration[8.1]
  def change
    remove_index :status_transitions, :changed_by_id
    remove_column :status_transitions, :changed_by_id, :bigint
  end
end
