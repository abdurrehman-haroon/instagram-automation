module Api
  module Config
    class ConversationPoliciesController < ApplicationController
      allow_browser versions: :all
      skip_forgery_protection

      def index
        policies = ConversationPolicy.order(key: :asc, flow_slug: :asc, version: :desc, id: :desc)
        render_success_response(data: { conversation_policies: policies.map { |policy| serialize(policy) } })
      end

      def create
        policy = ConversationPolicy.create!(conversation_policy_params.merge(is_active: false))
        render_success_response(
          data: { conversation_policy: serialize(policy) },
          message: "Conversation policy created",
          status: :created
        )
      end

      def update
        policy = ConversationPolicy.find(params[:id])
        policy.update!(conversation_policy_params)
        render_success_response(data: { conversation_policy: serialize(policy) }, message: "Conversation policy updated")
      end

      def activate
        policy = ConversationPolicy.find(params[:id])
        ConversationPolicy.transaction do
          ConversationPolicy.where(key: policy.key, flow_slug: policy.flow_slug, is_active: true).where.not(id: policy.id).update_all(is_active: false)
          policy.update!(is_active: true)
        end
        render_success_response(data: { conversation_policy: serialize(policy.reload) }, message: "Conversation policy activated")
      end

      private

      def conversation_policy_params
        base = params.require(:conversation_policy).permit(:key, :flow_slug, :version, :mode, :name, :description)
        raw_policy = params.require(:conversation_policy)[:policy]
        base[:policy] = raw_policy.respond_to?(:to_unsafe_h) ? raw_policy.to_unsafe_h : (raw_policy || {})
        base
      end

      def serialize(policy)
        {
          id: policy.id,
          key: policy.key,
          flow_slug: policy.flow_slug,
          version: policy.version,
          mode: policy.mode,
          is_active: policy.is_active,
          name: policy.name,
          description: policy.description,
          policy: policy.policy,
          created_at: policy.created_at,
          updated_at: policy.updated_at
        }
      end
    end
  end
end
