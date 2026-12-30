# For "Where customers stop": when the customer said they want an item, not when they only sent a link, and when they last
# asked about an order they placed before.
class AddWantedAndExistingOrderTimes < ActiveRecord::Migration[8.1]
  # How the bot's fixed reply to that question starts, in its three languages.
  ORDER_REPLIES = [
    "Thanks for checking in! Our team will look at your order%",
    "Shukriya! Hamari team aap ka order check%",
    "شکریہ! ہماری ٹیم آپ کا آرڈر چیک%"
  ].freeze

  def up
    add_column :leads, :wanted_at, :datetime
    add_column :instagram_conversations, :asked_about_order_at, :datetime

    execute <<~'SQL'
      UPDATE leads SET wanted_at = leads.created_at
      WHERE stage <> 'browsing'
        AND EXISTS (SELECT 1 FROM customer_items WHERE customer_items.lead_id = leads.id AND customer_items.status IN ('wants', 'ordered'))
        AND EXISTS (
          SELECT 1 FROM instagram_messages m
          WHERE m.instagram_conversation_id = leads.instagram_conversation_id AND m.role = 'customer'
            AND COALESCE(m.received_at, m.created_at) >= leads.created_at - INTERVAL '1 hour'
            AND regexp_replace(COALESCE(NULLIF(m.content, ''), m.voice_transcript, ''), 'https?://\S+', '', 'g') ~ '\S'
        )
    SQL
    likes = ORDER_REPLIES.map { |reply| "m.content LIKE #{connection.quote(reply)}" }.join(" OR ")
    execute <<~SQL
      UPDATE instagram_conversations SET asked_about_order_at = asked.at
      FROM (
        SELECT m.instagram_conversation_id AS id, MAX(COALESCE(m.sent_at, m.created_at)) AS at
        FROM instagram_messages m WHERE m.role = 'assistant' AND (#{likes}) GROUP BY 1
      ) asked
      WHERE asked.id = instagram_conversations.id
    SQL
  end

  def down
    remove_column :instagram_conversations, :asked_about_order_at
    remove_column :leads, :wanted_at
  end
end
