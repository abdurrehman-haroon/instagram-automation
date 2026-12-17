module Consumer
  # What the bot knows about the business: FAQs and policies.
  class KnowledgeController < ApplicationController
    def show
      content = InstagramAccount.singleton.business_content
      @faqs = content&.faq_entries || []
      @policies = content&.policy_entries || []
    end
  end
end
