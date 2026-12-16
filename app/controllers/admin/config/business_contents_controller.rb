module Admin
  module Config
    class BusinessContentsController < BaseController
      before_action :set_account
      before_action :set_business_content

      def show
      end

      def edit
      end

      # The profile, FAQs and policies are edited as JSON text.
      def update
        form = params[:instagram_account_business_content]
        profile = parse_json(form[:profile_json], :profile, Hash, @business_content.profile)
        faq_entries = parse_json(form[:faq_entries_json], :faq_entries, Array, @business_content.faq_entries)
        policy_entries = parse_json(form[:policy_entries_json], :policy_entries, Array, @business_content.policy_entries)
        return render :edit, status: :unprocessable_entity if @business_content.errors.any?

        if @business_content.update(profile: profile, faq_entries: faq_entries, policy_entries: policy_entries)
          redirect_to admin_config_business_content_path, notice: "Business content updated."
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

      # The parsed value, or the saved one with an error on the form when the text is not valid JSON of that kind.
      def parse_json(text, field, expected_class, saved_value)
        return saved_value if text.blank?

        parsed = JSON.parse(text)
        return parsed if parsed.is_a?(expected_class)

        @business_content.errors.add(field, "must be a JSON #{expected_class == Hash ? "object" : "array"}")
        saved_value
      rescue JSON::ParserError => e
        @business_content.errors.add(field, "contains invalid JSON: #{e.message}")
        saved_value
      end
    end
  end
end
