module NormalizesJsonAttributes
  extend ActiveSupport::Concern

  class_methods do
    def instagram_conversation_sales_checkpoint_state_normalizer(
      value,
      defaults:,
      product_reference_types:,
      city_statuses:,
      checkpoint_sources:
    )
      normalize_json_with_schema(value, defaults: defaults,
        booleans: [%w[commercial_checkpoints product_context_captured], %w[commercial_checkpoints pricing_discussed],
          %w[commercial_checkpoints delivery_discussed], %w[commercial_checkpoints charges_discussed],
          %w[commercial_checkpoints purchase_intent_confirmed], %w[buyer_details phone_number_collected]],
        presence: [%w[product_reference_value], %w[buyer_details phone_number_value],
          %w[buyer_details city_value], %w[assistant_state next_goal]],
        enums: {%w[product_reference_type] => { allowed: product_reference_types, fallback: "unknown" },
          %w[buyer_details city_status] => { allowed: city_statuses, fallback: "missing" },
          %w[assistant_state last_checkpoint_source] => { allowed: checkpoint_sources, fallback: nil }
        }
      )
    end

    def instagram_account_checkpoint_flow_definition_normalizer(value, supported_slugs:, defaults: { "checkpoints" => [] })
      source = normalize_json_with_schema(value, defaults: defaults)
      checkpoints = Array(source["checkpoints"]).filter_map do |checkpoint|
        next unless checkpoint.is_a?(Hash)

        normalized = checkpoint_flow_template(
          slug: checkpoint["slug"] || checkpoint[:slug],
          label: checkpoint["label"] || checkpoint[:label],
          description: checkpoint["description"] || checkpoint[:description],
          required_for_handoff: checkpoint.key?("required_for_handoff") ? checkpoint["required_for_handoff"] : checkpoint[:required_for_handoff],
          assistant_guidance: checkpoint["assistant_guidance"] || checkpoint[:assistant_guidance],
          quick_reply_enabled: checkpoint.key?("quick_reply_enabled") ? checkpoint["quick_reply_enabled"] : checkpoint[:quick_reply_enabled],
          follow_up_text: checkpoint["follow_up_text"] || checkpoint[:follow_up_text]
        )
        next unless supported_slugs.include?(normalized["slug"])

        normalized
      end

      if checkpoints.present?
        seen = {}
        checkpoints = checkpoints.reject do |checkpoint|
          slug = checkpoint["slug"]
          already_seen = seen[slug]
          seen[slug] = true
          already_seen
        end
      end

      { "checkpoints" => checkpoints }
    end

    private

    def normalize_json_with_schema(value, defaults:, booleans: [], presence: [], enums: {})
      state = defaults.deep_dup.deep_merge((value.is_a?(Hash) ? value : {}).deep_stringify_keys)

      Array(booleans).each do |path|
        write_json_path(
          state,
          path,
          ActiveModel::Type::Boolean.new.cast(read_json_path(state, path))
        )
      end

      Array(presence).each do |path|
        write_json_path(state, path, read_json_path(state, path).presence)
      end

      enums.each do |path, config|
        allowed = Array(config.fetch(:allowed))
        fallback = config[:fallback]
        current_value = read_json_path(state, path).to_s
        write_json_path(state, path, allowed.include?(current_value) ? current_value : fallback)
      end

      state
    end

    def checkpoint_flow_template(slug:, label:, description:, required_for_handoff:, assistant_guidance:, quick_reply_enabled: false, follow_up_text: nil)
      {
        "slug" => slug.to_s,
        "label" => label.to_s,
        "description" => description.to_s,
        "required_for_handoff" => ActiveModel::Type::Boolean.new.cast(required_for_handoff),
        "assistant_guidance" => assistant_guidance.to_s,
        "quick_reply_enabled" => ActiveModel::Type::Boolean.new.cast(quick_reply_enabled),
        "follow_up_text" => follow_up_text.presence
      }
    end

    def read_json_path(payload, path)
      Array(path).reduce(payload) do |memo, segment|
        break nil unless memo.is_a?(Hash)

        memo[segment.to_s]
      end
    end

    def write_json_path(payload, path, value)
      segments = Array(path).map(&:to_s)
      leaf_key = segments.pop
      target = segments.reduce(payload) do |memo, segment|
        memo[segment] = {} unless memo[segment].is_a?(Hash)
        memo[segment]
      end
      target[leaf_key] = value
    end
  end
end
