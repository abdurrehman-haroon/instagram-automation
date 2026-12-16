module Instagram
  # Updates the chat's running summary after a reply. Losing one update is harmless: the next one catches up.
  class ChatSummaryJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0

    def perform(conversation_id)
      conversation = InstagramConversation.find_by(id: conversation_id)
      return if conversation.nil?

      Ai::ChatSummarizer.new(conversation: conversation).call
    rescue StandardError => e
      Rails.logger.warn("chat_summary.failed conversation_id=#{conversation_id} error=#{e.class}: #{e.message}")
    end
  end
end
