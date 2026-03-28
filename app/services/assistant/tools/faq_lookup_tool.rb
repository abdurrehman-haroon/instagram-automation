module Assistant
  module Tools
    class FaqLookupTool
      extend Langchain::ToolDefinition

      def initialize(business_content:)
        @business_content = business_content
      end

      define_function :lookup_faq, description: "Look up a matching FAQ answer for a customer question." do
        property :question, type: "string", description: "The customer's question.", required: true
      end

      def lookup_faq(question:)
        entry = @business_content.match_faq_entry(query: question)
        return "No FAQ entry matched. Answer briefly and do not invent details." unless entry

        "FAQ: #{entry['title']}\n#{entry['answer']}"
      end
    end
  end
end
