class AddVoiceTranscriptToInstagramMessages < ActiveRecord::Migration[8.1]
  def change
    # What the customer said in a voice note. content stays what they typed.
    add_column :instagram_messages, :voice_transcript, :text
  end
end
