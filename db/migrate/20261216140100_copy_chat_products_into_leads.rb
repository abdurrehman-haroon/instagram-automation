# Copies the one product each chat remembered, the prices read from its links and the customer's details out of
# the chat's state into the new tables. The old state keys are left as they are, to be removed later.
class CopyChatProductsIntoLeads < ActiveRecord::Migration[8.1]
  class Conversation < ActiveRecord::Base
    self.table_name = "instagram_conversations"
  end

  class Contact < ActiveRecord::Base
    self.table_name = "instagram_contacts"
  end

  class Lead < ActiveRecord::Base
    self.table_name = "leads"
  end

  class Item < ActiveRecord::Base
    self.table_name = "customer_items"
  end

  VAT_RATE = BigDecimal("0.20")
  LANGUAGES = %w[english urdu roman_urdu].freeze

  def up
    Conversation.find_each do |conversation|
      state = conversation.conversation_state.is_a?(Hash) ? conversation.conversation_state : {}
      contact = Contact.find_by(id: conversation.instagram_contact_id)
      next if contact.nil?

      copy_details(contact, state)
      copy_lead(conversation, contact, state)
    end
  end

  def down
    Item.delete_all
    Lead.delete_all
  end

  private

  def copy_details(contact, state)
    details = state["customer_details"].is_a?(Hash) ? state["customer_details"] : {}
    attrs = {}
    attrs[:phone_number] = details["phone"] if contact.phone_number.blank? && details["phone"].present?
    attrs[:city] = details["city"] if contact.city.blank? && details["city"].present?
    attrs[:language] = state["language"] if LANGUAGES.include?(state["language"])
    contact.update_columns(attrs) if attrs.any?
  end

  def copy_lead(conversation, contact, state)
    prices = Array(state["custom_order_prices"]).select { |price| price.is_a?(Hash) }
    reference = state["product_reference_value"].presence
    return if prices.empty? && reference.nil? && conversation.lead_level.nil?

    ready = conversation.lead_level == "ready"
    lead = Lead.create!(
      instagram_conversation_id: conversation.id, instagram_contact_id: contact.id,
      stage: conversation.lead_level || "browsing",
      ready_at: (conversation.handoff_at if ready), emailed_at: (conversation.handoff_at if ready),
      # A ready lead whose handoff has ended was dealt with by the team.
      closed_at: (Time.current if ready && !conversation.handoff_active)
    )
    wanted = state["buyer_intent_strength"] == "strong"
    items = prices.map do |price|
      link = price["link"].presence
      { source: link ? "link" : "screenshot", url: link, name: price["name"].presence, order_type: "custom",
        price: price["amount"].presence, currency: price["currency"].presence, wants: wanted && [ link, price["name"] ].include?(reference) }
    end
    items << reference_item(state, wanted) unless reference.nil? || items.any? { |item| [ item[:url], item[:name] ].include?(reference) }
    items.uniq { |item| item[:url] || item[:name] }.each_with_index do |item, index|
      Item.create!(
        instagram_contact_id: contact.id, instagram_conversation_id: conversation.id, lead_id: lead.id,
        number: index + 1, source: item[:source], order_type: item[:order_type], name: item[:name], url: item[:url],
        media_id: item[:media_id], description: (state["image_description"].presence if item[:source] == "screenshot"),
        price: item[:price], currency: item[:currency], vat: vat(item), status: item[:wants] ? "wants" : "asked"
      )
    end
  end

  def reference_item(state, wanted)
    value = state["product_reference_value"]
    metadata = state["product_reference_metadata"].is_a?(Hash) ? state["product_reference_metadata"] : {}
    case state["product_reference_type"]
    when "external_link"
      { source: "link", url: value, order_type: "custom", wants: wanted }
    when "instagram_reference"
      { source: "our_post", media_id: metadata["media_id"].presence || value, name: metadata["title"].presence, order_type: "in_stock", wants: wanted }
    else
      screenshot = metadata["source"] == "screenshot"
      { source: screenshot ? "screenshot" : "description", name: value, order_type: screenshot ? "custom" : "unknown", wants: wanted }
    end
  end

  def vat(item)
    return unless item[:currency] == "GBP" && item[:price].present?

    amount = BigDecimal(item[:price].to_s)
    (amount * VAT_RATE / (1 + VAT_RATE)).round(2)
  rescue ArgumentError
    nil
  end
end
