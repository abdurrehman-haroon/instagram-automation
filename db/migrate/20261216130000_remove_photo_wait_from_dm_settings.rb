# Replies no longer wait for a photo: the AI is stopped and started again as soon as a newer message arrives.
class RemovePhotoWaitFromDmSettings < ActiveRecord::Migration[8.1]
  def change
    remove_column :dm_settings, :photo_wait_seconds, :integer, null: false, default: 8
  end
end
