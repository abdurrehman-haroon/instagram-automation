module Ai
  # Keeps a short summary of the messages the AI no longer sees word for word, so a long chat, or a customer who
  # comes back weeks later, is still understood. It runs after the reply is sent, never while the customer waits.
  # The team's own messages go in too, so the bot knows what they quoted or promised.
  class ChatSummarizer
    # Fold older messages in a few at a time, not on every message.
    FOLD_AT_LEAST = 6
    MAX_LENGTH = 1500

    PROMPT = <<~TEXT.freeze
      You keep a short summary of an Instagram DM chat between a shop and a customer, for the shop's assistant.
      Update the summary with the new messages. Keep only facts that matter later: the items they asked about,
      prices, delivery times or dates the shop or team gave, what the customer decided, and anything promised.
      Leave out greetings and small talk. Never invent anything. Write at most 8 short lines, oldest first,
      in English. Reply with the summary only.
    TEXT

    def initialize(conversation:, settings: DmSetting.current)
      @conversation = conversation
      @settings = settings
    end

    # The new summary, or nil when there was not enough to fold in yet.
    def call
      older = messages_to_fold
      return if older.size < FOLD_AT_LEAST

      summary = complete(older)
      return if summary.blank?

      conversation.update_columns(summary: summary.truncate(MAX_LENGTH), summary_through_message_id: older.last.id, summary_updated_at: Time.current)
      summary
    end

    private

    attr_reader :conversation, :settings

    # Messages before the ones the AI sees word for word, not yet in the summary.
    def messages_to_fold
      seen = conversation.instagram_messages.not_failed.order(id: :desc).limit(settings.max_context_messages).pluck(:id)
      return [] if seen.empty?

      conversation.instagram_messages.not_failed
        .where("instagram_messages.id > ?", conversation.summary_through_message_id || 0)
        .where("instagram_messages.id < ?", seen.min)
        .order(:id).to_a
    end

    def complete(messages)
      model = Ai::LlmFactory.build[:text_models].find { |candidate| Ai::ModelLimits.available?(candidate.name) }
      return if model.nil?

      lines = messages.map do |message|
        speaker = { "customer" => "customer", "assistant" => "shop assistant", "human" => "team member" }.fetch(message.role, message.role)
        "#{speaker}: #{message.summary.to_s.squish.truncate(400)}"
      end
      input = "summary so far:\n#{conversation.summary.presence || "- none"}\n\nnew messages:\n#{lines.join("\n")}"
      response = model.llm.chat(messages: [ { role: "system", content: PROMPT }, { role: "user", content: input } ], model: model.id, **model.chat_options)
      response.chat_completion.to_s.strip
    end
  end
end
