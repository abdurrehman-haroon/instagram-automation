require "test_helper"

class KnowledgeRetrieverTest < ActiveSupport::TestCase
  setup do
    skip "pgvector extension is not available in this environment" unless vector_extension_available?
  end

  test "returns relevant knowledge chunks for a query" do
    previous = ENV["ASSISTANT_LOCAL_EMBEDDINGS_ONLY"]
    ENV["ASSISTANT_LOCAL_EMBEDDINGS_ONLY"] = "true"

    account = create_connected_account!
    business_content = account.business_content || account.build_business_content
    business_content.profile = {
      company_name: "Atelier Lane",
      tone: "polished",
      company_description: "Designer imports from the US and UK"
    }
    business_content.faq_entries = []
    business_content.policy_entries = [
      {
        title: "Returns and exchanges",
        keywords: ["return", "exchange", "refund"],
        answer: "Return and exchange requests depend on sourcing channel and order stage."
      }
    ]
    business_content.save!

    Assistant::KnowledgeIndexer.new(account: account).call
    chunks = Assistant::KnowledgeRetriever.new(account: account, limit: 1).call(query: "return exchange sourcing channel order stage")

    assert_equal 1, chunks.size
    assert_equal "policy", chunks.first.source_kind
    assert_includes chunks.first.content.downcase, "return and exchange"
  ensure
    ENV["ASSISTANT_LOCAL_EMBEDDINGS_ONLY"] = previous
  end

  private

  def vector_extension_available?
    ActiveRecord::Base.connection.extension_enabled?("vector")
  rescue StandardError
    false
  end
end
