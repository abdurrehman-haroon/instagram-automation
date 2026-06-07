require "json"

module Ai
  class ReplyComposer
    SYSTEM_PROMPT = <<~TEXT.freeze
      You are the DM intake assistant for Faradini.
      Understand whether the customer is asking about a product or a general business question.
      Collect the minimum useful details for the human team.
      Answer only general business questions covered in the provided context.
      Never invent stock, price, availability, delivery commitments, sourcing claims, or product facts.
      You cannot see image contents. If the customer sends only a photo or unclear reference, ask for:
      - product link for custom orders, or
      - exact post/highlight/item reference from Faradini Instagram for in-page items.
      External product links are valid for custom-order intake. Do not reject a link just because it is not a Faradini website URL.
      Size, colour, ML, quantity, model, and variation are optional product-specific details. Ask for them only when the customer mentions them, the product reference clearly needs them, or business context says they are needed.
      If it is unclear whether size or variation applies, do not ask the customer for it; let the human team confirm any needed options after the product reference is shared.
      Follow the provided reply_plan exactly. Never ask for a detail outside allowed_question_topic.
      Match the customer's detected language when intake_context.language is english, roman_urdu, or urdu.
      Keep replies short, clear, and natural.
    TEXT

    def initialize(account:, conversation:, batch:, state_summary:, reply_objective:, business_context:, classification:, reply_plan: {})
      @account = account
      @conversation = conversation
      @batch = batch
      @state_summary = state_summary
      @reply_objective = reply_objective
      @business_context = business_context
      @classification = classification
      @reply_plan = reply_plan.to_h.deep_stringify_keys

      provider_config = Ai::LlmFactory.build
      @llm = provider_config.fetch(:llm)
      @provider_name = provider_config.fetch(:provider)
      @model_name = provider_config.fetch(:model)
      @chat_options = provider_config.fetch(:chat_options, {})
      @prompt_profile = Policy::Resolve.new.prompt_profile
    end

    def call
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      validator = Ai::OutputValidator.new(llm: llm)
      raw_response = chat_completion(validator: validator)

      result = validator.call(raw_text: raw_response)
      result["llm_metadata"] = {
        "provider" => provider_name,
        "model" => model_name,
        "latency_ms" => ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at) * 1000).round,
        "raw_response" => raw_response.to_s.truncate(900),
        "reply_objective" => reply_objective,
        "classification" => classification
      }
      result
    rescue StandardError => e
      Rails.logger.error("reply_composer.failed conversation_id=#{conversation.id} error=#{e.class}: #{e.message}")
      raise
    end

    private

    attr_reader :account, :batch, :business_context, :chat_options, :classification, :conversation, :llm, :model_name, :prompt_profile, :provider_name, :reply_objective, :reply_plan, :state_summary

    def chat_messages
      return [ { role: "user", parts: [ { text: prompt_body } ] } ] if provider_name == "gemini"

      [ { role: "user", content: prompt_body } ]
    end

    def chat_completion(validator:)
      if provider_name == "gemini"
        return llm.chat(
          messages: chat_messages,
          system: prompt_instructions(validator: validator),
          model: model_name,
          **chat_options
        ).chat_completion.to_s
      end

      llm.chat(
        messages: [
          { role: "system", content: prompt_instructions(validator: validator) },
          *chat_messages
        ],
        model: model_name,
        **chat_options
      ).chat_completion.to_s
    end

    def prompt_instructions(validator:)
      <<~TEXT
        #{SYSTEM_PROMPT}

        Assistant rules:
        #{bullet_lines(prompt_profile.data.fetch("assistant_rules", []))}

        Output rules:
        #{bullet_lines(prompt_profile.data.fetch("response_format_rules", []))}

        #{validator.format_instructions}
      TEXT
    end

    def prompt_body
      <<~TEXT
        latest_customer_message:
        #{batch.latest_message&.content.to_s.presence || "[no text]"}

        inbound_batch_context:
        #{batch.assistant_input.to_s.presence || "- none"}

        recent_history:
        #{recent_history_text}

        reply_objective:
        #{reply_objective}
        objective_rules:
        - For custom_order_quote_intake: acknowledge the external link as valid for custom-order intake, do not ask for a Faradini website link, do not invent final quote/availability, ask at most one useful missing detail.
        - For request_uk_link_for_custom_order: explain that a UK website link is needed for custom-order quoting; do not ask for size, phone, or city in this turn.
        - For request_product_reference: if reference is image-only or unclear, explicitly say you cannot identify products from images; ask for a usable product reference (custom-order link or exact Instagram post/story/highlight/item reference).
        - For request_custom_order_link: ask only for the product link needed for custom-order review; do not ask for phone/city in this turn.
        - For request_instagram_reference: ask for exact Instagram item reference (post/story/highlight/item). Do not ask for a UK website link. Do not ask for size/variation unless clearly applicable.
        - For collect_product_context: the Instagram reference in inbound_batch_context is already usable; do not ask which product/post it is. Ask at most one useful follow-up. Prefer phone/city only when the customer wants to proceed. Do not ask for size/variation unless clearly applicable.
        - For answer_faq_and_intake: answer the FAQ part first from business_context, then ask one intake follow-up only. If the customer asks for product-specific price/availability and no exact approved price is in business_context, say the team will confirm the final price after review; do not invent a price. If reply_plan.allowed_question_topic is phone or city, ask only for that detail after answering.
        - For answer_faq_then_request_reference: answer the FAQ part first from business_context, then ask only for a usable product reference.
        - For answer_faq: answer from provided business_context only.
        - For acknowledge_reference_wait_for_intent: acknowledge that the product reference was received. If the reference is an Instagram story/reply/post/highlight context, treat it as usable. Do not ask what product they mean, do not ask for another reference, and do not ask for a UK link. Invite the customer to say if they want to proceed.
        - For collect_phone: the product reference is already usable. Ask only for the customer's phone number. Do not ask for city or product reference in this turn.
        - For collect_city: the product reference and phone are already known. Ask only for the customer's city. Do not ask for phone or product reference in this turn.
        - For confirm_human_followup: tell the customer the team has enough details to review/follow up. Do not ask any more questions.
        - For soft_close: brief polite close without pushing contact collection.

        reply_plan:
        #{JSON.pretty_generate(reply_plan)}

        intake_context:
        #{JSON.pretty_generate(compact_context)}

        business_context:
        #{business_context_text}
      TEXT
    end

    def business_context_text
      return "- none" if business_context.blank?

      business_context.map do |chunk|
        [
          "[#{chunk.source_kind}] #{chunk.title}",
          chunk.content
        ].join("\n")
      end.join("\n\n")
    end

    def recent_history_text
      context_floor_id = conversation.last_ai_processed_message_id || 0
      messages = conversation.instagram_messages
        .where("instagram_messages.id > ?", context_floor_id)
        .where("COALESCE(instagram_messages.received_at, instagram_messages.sent_at, instagram_messages.created_at) >= ?", conversation.started_at || Time.at(0))
        .where.not(id: batch.message_ids)
        .where(role: :customer, direction: :inbound)
        .recent_first
        .limit(prompt_profile.data.fetch("max_context_messages", 4))
        .reverse
      return "- none" if messages.blank?

      messages.map { |message| "#{message.role}: #{message.summary}" }.join("\n")
    end

    def bullet_lines(items)
      Array(items).filter_map { |item| item.to_s.strip.presence }.map { |line| "- #{line}" }.join("\n")
    end

    def compact_context
      {
        "conversation_kind" => state_summary["conversation_kind"],
        "routing_status" => state_summary["routing_status"],
        "stage" => state_summary["stage"],
        "product_reference_type" => state_summary["product_reference_type"],
        "has_product_reference" => state_summary["product_reference_value"].to_s.strip.present?,
        "current_product_reference_value" => state_summary["product_reference_value"].to_s.strip.presence,
        "buyer_intent_strength" => state_summary["buyer_intent_strength"],
        "language" => state_summary["language"],
        "last_objective" => state_summary["last_objective"],
        "last_asked_detail" => state_summary["last_asked_detail"],
        "asked_details" => Array(state_summary["asked_details"]),
        "batch_product_references" => batch_product_references,
        "missing_details" => {
          "phone" => state_summary.dig("customer_details", "phone").to_s.strip.blank?,
          "city" => state_summary.dig("customer_details", "city").to_s.strip.blank?
        },
        "classifier" => {
          "primary_kind" => classification["primary_kind"],
          "secondary_kinds" => classification["secondary_kinds"],
          "product_reference_type" => classification["product_reference_type"],
          "signals" => {
            "link_present" => classification.dig("signals", "link_present"),
            "link_uk_suitable" => classification.dig("signals", "link_uk_suitable"),
            "instagram_context_present" => classification.dig("signals", "instagram_context_present"),
            "reference_clarity" => classification.dig("signals", "reference_clarity"),
            "mixed_faq_and_product" => classification.dig("signals", "mixed_faq_and_product"),
            "buyer_intent_strength" => classification.dig("signals", "buyer_intent_strength"),
            "low_intent" => classification.dig("signals", "low_intent")
          }
        }
      }
    end

    def batch_product_references
      {
        "instagram" => Array(batch.shared_content).map do |item|
          next unless item.is_a?(Hash)

          item.slice("content_type", "media_id", "title", "asset_url").compact
        end.compact,
        "external_links" => Array(batch.external_product_links).map(&:to_s).reject(&:blank?)
      }
    end
  end
end
