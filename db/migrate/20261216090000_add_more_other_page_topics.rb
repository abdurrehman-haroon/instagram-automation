class AddMoreOtherPageTopics < ActiveRecord::Migration[8.1]
  OLD_TOPICS = [
    "furniture", "sofa", "bubble sofa", "sofa set", "dining table", "coffee table", "side table", "console table",
    "trolley", "trolly", "serving trolley", "bed", "wardrobe", "cabinet", "bookshelf", "home decor", "almari", "almirah", "kursi", "kursiyan", "mez"
  ].freeze
  # "dining set" and "chair" went unnoticed: the AI does not always catch furniture by itself.
  NEW_WORDS = [ "dining", "dining set", "table", "chair", "stool", "ottoman", "mattress", "dresser", "shoe rack", "drawer" ].freeze

  def up
    change_column_default :dm_settings, :other_page_topics, OLD_TOPICS + NEW_WORDS
    # Add the words to the existing row too, keeping any the team added or removed themselves.
    NEW_WORDS.each do |word|
      execute <<~SQL
        UPDATE dm_settings SET other_page_topics = array_append(other_page_topics, #{connection.quote(word)})
        WHERE NOT (#{connection.quote(word)} = ANY(other_page_topics))
      SQL
    end
  end

  def down
    change_column_default :dm_settings, :other_page_topics, OLD_TOPICS
  end
end
