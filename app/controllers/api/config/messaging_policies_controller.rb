module Api
  module Config
    class MessagingPoliciesController < ApplicationController
      allow_browser versions: :all
      skip_forgery_protection

      def index
        policies = MessagingPolicy.order(key: :asc, version: :desc, id: :desc)
        render_success_response(data: { messaging_policies: policies.map { |policy| serialize(policy) } })
      end

      def create
        policy = MessagingPolicy.create!(messaging_policy_params.merge(is_active: false))
        render_success_response(
          data: { messaging_policy: serialize(policy) },
          message: "Messaging policy created",
          status: :created
        )
      end

      def update
        policy = MessagingPolicy.find(params[:id])
        policy.update!(messaging_policy_params)
        render_success_response(data: { messaging_policy: serialize(policy) }, message: "Messaging policy updated")
      end

      def activate
        policy = MessagingPolicy.find(params[:id])
        MessagingPolicy.transaction do
          MessagingPolicy.where(key: policy.key, is_active: true).where.not(id: policy.id).update_all(is_active: false)
          policy.update!(is_active: true)
        end
        render_success_response(data: { messaging_policy: serialize(policy.reload) }, message: "Messaging policy activated")
      end

      private

      def messaging_policy_params
        base = params.require(:messaging_policy).permit(:key, :version, :name, :description)
        raw_policy = params.require(:messaging_policy)[:policy]
        base[:policy] = raw_policy.respond_to?(:to_unsafe_h) ? raw_policy.to_unsafe_h : (raw_policy || {})
        base
      end

      def serialize(policy)
        {
          id: policy.id,
          key: policy.key,
          version: policy.version,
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
