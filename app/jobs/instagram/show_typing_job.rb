module Instagram
  # Shows "typing..." in the customer's chat. Its own job, because the call to Meta takes about a second
  # and the reply shouldn't wait for it. A failure only costs the indicator, so there is no retry or alert.
  class ShowTypingJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0

    def perform(conversation_id)
      conversation = InstagramConversation.find_by(id: conversation_id)
      Dms::Sender.new(conversation: conversation).show_typing if conversation
    end
  end
end
