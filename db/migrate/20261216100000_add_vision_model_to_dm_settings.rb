class AddVisionModelToDmSettings < ActiveRecord::Migration[8.1]
  def change
    # The model that looks at customers' photos and screenshots, set on the DM settings page like the others.
    add_column :dm_settings, :vision_model, :string, null: false, default: "qwen/qwen3.8-27b"
  end
end
