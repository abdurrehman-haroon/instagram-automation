module Workflow
  module Contacts
    class DetailPersister
    def initialize(conversation:, extracted_details:, current_state: nil)
      @conversation = conversation
      @contact = conversation.instagram_contact
      @extracted_details = extracted_details.stringify_keys
      @current_state = conversation.class.normalize_sales_checkpoint_state(current_state || conversation.sales_checkpoint_state)
    end

    def call
      persist_contact_details!

      {
        "phone_number_collected" => contact.phone_number.present?,
        "phone_number_value" => contact.phone_number.presence,
        "city_status" => resolved_city_status,
        "city_value" => contact.city.presence
      }
    end

    private

    attr_reader :contact, :conversation, :current_state, :extracted_details

    def persist_contact_details!
      updates = {}
      updates[:phone_number] = extracted_details["phone_number"] if extracted_details["phone_number_collected"] && extracted_details["phone_number"].present?

      if %w[collected other].include?(extracted_details["city_status"]) && extracted_details["city_value"].present?
        updates[:city] = extracted_details["city_value"]
      end

      contact.update!(updates) if updates.any?
    end

    def resolved_city_status
      return "other" if contact.city.to_s == "Other"
      return "collected" if contact.city.present?

      existing_status = current_state.dig("buyer_details", "city_status").to_s
      InstagramConversation.city_statuses.include?(existing_status) ? existing_status : "missing"
    end
    end
  end
end
