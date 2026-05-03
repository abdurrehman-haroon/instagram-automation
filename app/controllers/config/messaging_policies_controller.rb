module Config
  class MessagingPoliciesController < ApplicationController
    before_action :set_messaging_policy, only: %i[show edit update activate duplicate]

    def index
      @messaging_policies = MessagingPolicy.order(key: :asc, version: :desc, id: :desc)
    end

    def show
    end

    def new
      @messaging_policy = MessagingPolicy.new(
        key: "default",
        version: next_version_for(key: "default"),
        policy: MessagingPolicy::DEFAULT_POLICY.deep_dup
      )
    end

    def create
      @messaging_policy = MessagingPolicy.new(messaging_policy_params)
      @messaging_policy.policy = parsed_json_object(params[:messaging_policy][:policy_json], field: :policy, fallback: {})
      return render :new, status: :unprocessable_entity if @messaging_policy.errors.any?

      if @messaging_policy.save
        redirect_to config_messaging_policies_path, notice: "Messaging policy created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @messaging_policy.assign_attributes(messaging_policy_params)
      @messaging_policy.policy = parsed_json_object(params[:messaging_policy][:policy_json], field: :policy, fallback: @messaging_policy.policy)
      return render :edit, status: :unprocessable_entity if @messaging_policy.errors.any?

      if @messaging_policy.save
        redirect_to config_messaging_policies_path, notice: "Messaging policy updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def activate
      MessagingPolicy.transaction do
        MessagingPolicy.where(key: @messaging_policy.key, is_active: true).where.not(id: @messaging_policy.id).update_all(is_active: false)
        @messaging_policy.update!(is_active: true)
      end

      redirect_to config_messaging_policies_path, notice: "Messaging policy activated."
    end

    def duplicate
      dup_record = @messaging_policy.dup
      dup_record.version = next_version_for(key: @messaging_policy.key)
      dup_record.is_active = false
      dup_record.name = [@messaging_policy.name, "Copy"].compact.join(" - ")
      dup_record.save!
      redirect_to edit_config_messaging_policy_path(dup_record), notice: "Messaging policy duplicated as new version."
    end

    private

    def set_messaging_policy
      @messaging_policy = MessagingPolicy.find(params[:id])
    end

    def messaging_policy_params
      params.require(:messaging_policy).permit(:key, :version, :name, :description)
    end

    def next_version_for(key:)
      (MessagingPolicy.where(key: key).maximum(:version) || 0) + 1
    end

    def parsed_json_object(raw, field:, fallback:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      unless parsed.is_a?(Hash)
        @messaging_policy.errors.add(field, "must be a JSON object")
        return fallback
      end
      parsed
    rescue JSON::ParserError => e
      @messaging_policy.errors.add(field, "contains invalid JSON: #{e.message}")
      fallback
    end
  end
end
