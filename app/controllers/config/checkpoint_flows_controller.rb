module Config
  class CheckpointFlowsController < ApplicationController
    before_action :set_account
    before_action :set_checkpoint_flow, only: %i[edit update activate]

    def index
      @checkpoint_flows = @account.instagram_account_checkpoint_flows.order(is_active: :desc, updated_at: :desc, id: :desc)
    end

    def new
      @checkpoint_flow = @account.instagram_account_checkpoint_flows.new(
        is_active: false,
        definition: { "checkpoints" => [] }
      )
    end

    def create
      @checkpoint_flow = @account.instagram_account_checkpoint_flows.new(checkpoint_flow_params)
      @checkpoint_flow.definition = parsed_json_object(params[:instagram_account_checkpoint_flow][:definition_json], field: :definition, fallback: { "checkpoints" => [] })
      return render :new, status: :unprocessable_entity if @checkpoint_flow.errors.any?

      if @checkpoint_flow.save
        redirect_to config_checkpoint_flows_path, notice: "Checkpoint flow created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @checkpoint_flow.assign_attributes(checkpoint_flow_params)
      @checkpoint_flow.definition = parsed_json_object(params[:instagram_account_checkpoint_flow][:definition_json], field: :definition, fallback: @checkpoint_flow.definition)
      return render :edit, status: :unprocessable_entity if @checkpoint_flow.errors.any?

      if @checkpoint_flow.save
        redirect_to config_checkpoint_flows_path, notice: "Checkpoint flow updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def activate
      InstagramAccountCheckpointFlow.transaction do
        @account.instagram_account_checkpoint_flows.where(is_active: true).where.not(id: @checkpoint_flow.id).update_all(is_active: false)
        @checkpoint_flow.update!(is_active: true)
      end

      redirect_to config_checkpoint_flows_path, notice: "Checkpoint flow activated."
    end

    private

    def set_account
      @account = InstagramAccount.singleton
      @account.save! unless @account.persisted?
    end

    def set_checkpoint_flow
      @checkpoint_flow = @account.instagram_account_checkpoint_flows.find(params[:id])
    end

    def checkpoint_flow_params
      params.require(:instagram_account_checkpoint_flow).permit(:name, :slug, :is_active)
    end

    def parsed_json_object(raw, field:, fallback:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      unless parsed.is_a?(Hash)
        @checkpoint_flow.errors.add(field, "must be a JSON object")
        return fallback
      end
      parsed
    rescue JSON::ParserError => e
      @checkpoint_flow.errors.add(field, "contains invalid JSON: #{e.message}")
      fallback
    end
  end
end
