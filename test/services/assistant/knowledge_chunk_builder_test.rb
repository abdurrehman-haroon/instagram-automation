require "test_helper"

class KnowledgeChunkBuilderTest < ActiveSupport::TestCase
  test "builds profile faq and policy chunks from account business content" do
    account = create_connected_account!
    business_content = account.business_content || account.build_business_content
    business_content.profile = {
      company_name: "Atelier Lane",
      tone: "polished",
      company_description: "Designer imports from the US and UK"
    }
    business_content.faq_entries = [
      {
        title: "Ordering",
        keywords: ["order", "buy"],
        answer: "Send the product reference and we will review it."
      }
    ]
    business_content.policy_entries = [
      {
        title: "Returns",
        keywords: ["return", "exchange"],
        answer: "Returns depend on sourcing and order stage."
      }
    ]
    business_content.save!

    chunks = Assistant::KnowledgeChunkBuilder.new(account: account).call

    assert_equal 3, chunks.size
    assert_equal %w[faq policy profile], chunks.map { |chunk| chunk[:source_kind] }.sort
    assert_equal "profile", chunks.first[:source_key]
    assert_includes chunks.first[:content], "Atelier Lane"
  end
end
