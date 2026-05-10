module Config
  class BusinessContentsController < ApplicationController
    include Config::JsonParsing

    before_action :set_account
    before_action :set_business_content

    def show
    end

    def edit
    end

    def update
      profile = parse_json_object!(params[:instagram_account_business_content][:profile_json], field_name: :profile, fallback: @business_content.profile)
      faq_entries = parse_json_array!(params[:instagram_account_business_content][:faq_entries_json], field_name: :faq_entries, fallback: @business_content.faq_entries)
      policy_entries = parse_json_array!(params[:instagram_account_business_content][:policy_entries_json], field_name: :policy_entries, fallback: @business_content.policy_entries)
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

    def json_parse_target
      @business_content
    end
  end
end
