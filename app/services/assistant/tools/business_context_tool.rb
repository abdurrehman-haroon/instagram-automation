module Assistant
  module Tools
    class BusinessContextTool
      extend Langchain::ToolDefinition

      def initialize(business_content:)
        @business_content = business_content
      end

      define_function :lookup_business_context, description: "Return core business context such as company summary, tone, and allowed claims." do
        property :topic, type: "string", description: "Optional topic to focus the response.", required: false
      end

      def lookup_business_context(topic: nil)
        context = @business_content.summary
        return context if topic.blank?

        "#{context}\nTopic requested: #{topic}"
      end
    end
  end
end
