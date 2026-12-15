class AddOtherPageToDmSettings < ActiveRecord::Migration[8.1]
  TOPICS = [
    "furniture", "sofa", "bubble sofa", "sofa set", "dining table", "coffee table", "side table", "console table",
    "trolley", "trolly", "serving trolley", "bed", "wardrobe", "cabinet", "bookshelf", "home decor", "almari", "almirah", "kursi", "kursiyan", "mez"
  ].freeze

  def change
    # Questions about these topics belong to another of the business's Instagram pages. The bot sends the
    # customer there with a fixed reply instead of treating them as a lead. Off while the username is blank.
    add_column :dm_settings, :other_page_username, :string
    add_column :dm_settings, :other_page_topics, :string, array: true, null: false, default: TOPICS

    # Messages that start from an Instagram ad.
    remove_check_constraint :instagram_messages, name: "chk_instagram_messages_message_type",
      expression: "message_type IN ('button_tap', 'voice_note', 'image', 'video', 'story_reply', 'story_mention', 'shared_post', 'file', 'text', 'follow_up', 'other')"
    add_check_constraint :instagram_messages,
      "message_type IN ('button_tap', 'voice_note', 'image', 'video', 'story_reply', 'story_mention', 'shared_post', 'ad_reply', 'file', 'text', 'follow_up', 'other')",
      name: "chk_instagram_messages_message_type"
  end
end
