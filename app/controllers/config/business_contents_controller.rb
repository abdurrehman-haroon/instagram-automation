module Config
  class BusinessContentsController < ApplicationController
    before_action :set_account
    before_action :set_business_content

    def show
    end

    def edit
    end

    def update
      profile = parsed_json_object(params[:instagram_account_business_content][:profile_json], field: :profile, fallback: @business_content.profile)
      faq_entries = parsed_json_array(params[:instagram_account_business_content][:faq_entries_json], field: :faq_entries, fallback: @business_content.faq_entries)
      policy_entries = parsed_json_array(params[:instagram_account_business_content][:policy_entries_json], field: :policy_entries, fallback: @business_content.policy_entries)
      return render :edit, status: :unprocessable_entity if @business_content.errors.any?

      if @business_content.update(profile: profile, faq_entries: faq_entries, policy_entries: policy_entries)
        redirect_to config_business_content_path, notice: "Business content updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private

    def set_account
      @account = InstagramAccount.singleton
      @account.save! unless @account.persisted?
    end

    def set_business_content
      @business_content = @account.business_content || @account.build_business_content(
        profile: {},
        faq_entries: [],
        policy_entries: []
      )
    end

    def parsed_json_object(raw, field:, fallback:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      unless parsed.is_a?(Hash)
        @business_content.errors.add(field, "must be a JSON object")
        return fallback
      end
      parsed
    rescue JSON::ParserError => e
      @business_content.errors.add(field, "contains invalid JSON: #{e.message}")
      fallback
    end

    def parsed_json_array(raw, field:, fallback:)
      parsed = raw.present? ? JSON.parse(raw) : fallback
      unless parsed.is_a?(Array)
        @business_content.errors.add(field, "must be a JSON array")
        return fallback
      end
      parsed
    rescue JSON::ParserError => e
      @business_content.errors.add(field, "contains invalid JSON: #{e.message}")
      fallback
    end
  end
end
