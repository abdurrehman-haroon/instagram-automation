require "test_helper"

module Ai
  class ChatSummarizerTest < ActiveSupport::TestCase
    setup do
      @conversation = create_conversation!
      DmSetting.current.update!(max_context_messages: 4)
      @inputs = []
    end

    test "folds the messages the AI no longer sees into the summary, team messages included" do
      9.times { |i| create_dm!(@conversation, :customer, "message #{i}") }
      create_dm!(@conversation, :human, "Team: Rs 9,000 for the bag")
      @conversation.instagram_messages.order(:id).first(6).last.update!(role: "human", content: "Team: delivery in 5 days")

      summarize("They want the red bag. Team said delivery in 5 days.")

      assert_equal "They want the red bag. Team said delivery in 5 days.", @conversation.reload.summary
      assert_includes @inputs.last, "team member: Team: delivery in 5 days"
      assert_not_includes @inputs.last, "Rs 9,000", "the AI still sees the newest messages word for word"
      assert_equal @conversation.instagram_messages.order(:id).first(6).last.id, @conversation.summary_through_message_id
    end

    test "waits until enough messages have dropped out of view, then carries the old summary on" do
      7.times { |i| create_dm!(@conversation, :customer, "message #{i}") }
      assert_nil summarize("unused")
      assert_empty @inputs

      @conversation.update!(summary: "Asked about the red bag.")
      3.times { |i| create_dm!(@conversation, :customer, "later #{i}") }
      summarize("Asked about the red bag, then the wallet.")

      assert_includes @inputs.last, "summary so far:\nAsked about the red bag."
      assert_equal "Asked about the red bag, then the wallet.", @conversation.reload.summary
    end

    private

    def summarize(answer)
      inputs = @inputs
      llm = Object.new
      llm.define_singleton_method(:chat) do |messages:, **|
        inputs << messages.last[:content]
        Struct.new(:chat_completion).new(answer)
      end
      model = LlmFactory::Model.new(name: "groq:test-model", provider: "groq", id: "test-model", llm: llm, chat_options: {})
      LlmFactory.stub(:build, { text_models: [ model ], vision_models: [] }) do
        ChatSummarizer.new(conversation: @conversation).call
      end
    end
  end
end
