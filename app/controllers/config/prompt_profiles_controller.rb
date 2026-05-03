module Config
  class PromptProfilesController < ApplicationController
    before_action :set_prompt_profile, only: %i[show edit update activate duplicate]

    def index
      @prompt_profiles = PromptProfile.order(key: :asc, version: :desc, id: :desc)
    end

    def show
    end

    def new
      @prompt_profile = PromptProfile.new(
        key: "default",
        version: next_version_for(key: "default"),
        profile: PromptProfile::DEFAULT_PROFILE.deep_dup
      )
    end

    def create
      @prompt_profile = PromptProfile.new(prompt_profile_params)
      @prompt_profile.profile = parsed_json_object(params[:prompt_profile][:profile_json], field: :profile, fallback: {})
      return render :new, status: :unprocessable_entity if @prompt_profile.errors.any?

      if @prompt_profile.save
        redirect_to config_prompt_profiles_path, notice: "Prompt profile created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      @prompt_profile.assign_attributes(prompt_profile_params)
      @prompt_profile.profile = parsed_json_object(params[:prompt_profile][:profile_json], field: :profile, fallback: @prompt_profile.profile)
      return render :edit, status: :unprocessable_entity if @prompt_profile.errors.any?

      if @prompt_profile.save
        redirect_to config_prompt_profiles_path, notice: "Prompt profile updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def activate
      PromptProfile.transaction do
        PromptProfile.where(key: @prompt_profile.key, is_active: true).where.not(id: @prompt_profile.id).update_all(is_active: false)
        @prompt_profile.update!(is_active: true)
      end

      redirect_to config_prompt_profiles_path, notice: "Prompt profile activated."
    end

    def duplicate
      dup_record = @prompt_profile.dup
      dup_record.version = next_version_for(key: @prompt_profile.key)
      dup_record.is_active = false
      dup_record.name = [@prompt_profile.name, "Copy"].compact.join(" - ")
      dup_record.save!
      redirect_to edit_config_prompt_profile_path(dup_record), notice: "Prompt profile duplicated as new version."
    end

    private

    def set_prompt_profile
      @prompt_profile = PromptProfile.find(params[:id])
    end

    def prompt_profile_params
      params.require(:prompt_profile).permit(:key, :version, :name, :description)
    end

    def next_version_for(key:)
      (PromptProfile.where(key: key).maximum(:version) || 0) + 1
    end

    def parsed_json_object(raw, field:, fallback:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      unless parsed.is_a?(Hash)
        @prompt_profile.errors.add(field, "must be a JSON object")
        return fallback
      end
      parsed
    rescue JSON::ParserError => e
      @prompt_profile.errors.add(field, "contains invalid JSON: #{e.message}")
      fallback
    end
  end
end
