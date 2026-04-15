module Config
  class ConversationPoliciesController < ApplicationController
    before_action :set_conversation_policy, only: %i[edit update activate]

    def index
      @conversation_policies = ConversationPolicy.order(key: :asc, flow_slug: :asc, version: :desc, id: :desc)
    end

    def new
      @conversation_policy = ConversationPolicy.new(
        key: "default",
        mode: "hybrid_soft_gate",
        version: next_version_for(key: "default", flow_slug: nil),
        policy: ConversationPolicy::DEFAULT_POLICY.deep_dup
      )
    end

    def create
      @conversation_policy = ConversationPolicy.new(conversation_policy_params)
      @conversation_policy.policy = parsed_json_object(params[:conversation_policy][:policy_json], field: :policy, fallback: {})
      return render :new, status: :unprocessable_entity if @conversation_policy.errors.any?

      if @conversation_policy.save
        redirect_to config_conversation_policies_path, notice: "Conversation policy created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @conversation_policy.assign_attributes(conversation_policy_params)
      @conversation_policy.policy = parsed_json_object(params[:conversation_policy][:policy_json], field: :policy, fallback: @conversation_policy.policy)
      return render :edit, status: :unprocessable_entity if @conversation_policy.errors.any?

      if @conversation_policy.save
        redirect_to config_conversation_policies_path, notice: "Conversation policy updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def activate
      ConversationPolicy.transaction do
        ConversationPolicy.where(key: @conversation_policy.key, flow_slug: @conversation_policy.flow_slug, is_active: true)
          .where.not(id: @conversation_policy.id)
          .update_all(is_active: false)
        @conversation_policy.update!(is_active: true)
      end

      redirect_to config_conversation_policies_path, notice: "Conversation policy activated."
    end

    private

    def set_conversation_policy
      @conversation_policy = ConversationPolicy.find(params[:id])
    end

    def conversation_policy_params
      params.require(:conversation_policy).permit(:key, :flow_slug, :version, :mode, :name, :description)
    end

    def next_version_for(key:, flow_slug:)
      (ConversationPolicy.where(key: key, flow_slug: flow_slug).maximum(:version) || 0) + 1
    end

    def parsed_json_object(raw, field:, fallback:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      unless parsed.is_a?(Hash)
        @conversation_policy.errors.add(field, "must be a JSON object")
        return fallback
      end
      parsed
    rescue JSON::ParserError => e
      @conversation_policy.errors.add(field, "contains invalid JSON: #{e.message}")
      fallback
    end
  end
end
