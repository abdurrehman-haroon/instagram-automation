module Assistant
  module Tools
    class PolicyLookupTool
      extend Langchain::ToolDefinition

      def initialize(business_content:)
        @business_content = business_content
      end

      define_function :lookup_policy, description: "Look up a policy paragraph for pricing, support, returns, availability, or similar rules." do
        property :question, type: "string", description: "The customer's policy-related question.", required: true
      end

      def lookup_policy(question:)
        entry = @business_content.match_policy_entry(query: question)
        return "No policy entry matched. Do not invent policy details. Offer a human follow-up if needed." unless entry

        "Policy: #{entry['title']}\n#{entry['answer']}"
      end
    end
  end
end
