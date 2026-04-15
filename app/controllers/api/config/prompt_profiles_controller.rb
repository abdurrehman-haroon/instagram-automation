module Api
  module Config
    class PromptProfilesController < ApplicationController
      allow_browser versions: :all
      skip_forgery_protection

      def index
        profiles = PromptProfile.order(key: :asc, version: :desc, id: :desc)
        render_success_response(data: { prompt_profiles: profiles.map { |profile| serialize(profile) } })
      end

      def create
        profile = PromptProfile.create!(prompt_profile_params.merge(is_active: false))
        render_success_response(
          data: { prompt_profile: serialize(profile) },
          message: "Prompt profile created",
          status: :created
        )
      end

      def update
        profile = PromptProfile.find(params[:id])
        profile.update!(prompt_profile_params)
        render_success_response(data: { prompt_profile: serialize(profile) }, message: "Prompt profile updated")
      end

      def activate
        profile = PromptProfile.find(params[:id])
        PromptProfile.transaction do
          PromptProfile.where(key: profile.key, is_active: true).where.not(id: profile.id).update_all(is_active: false)
          profile.update!(is_active: true)
        end
        render_success_response(data: { prompt_profile: serialize(profile.reload) }, message: "Prompt profile activated")
      end

      private

      def prompt_profile_params
        base = params.require(:prompt_profile).permit(:key, :version, :name, :description)
        raw_profile = params.require(:prompt_profile)[:profile]
        base[:profile] = raw_profile.respond_to?(:to_unsafe_h) ? raw_profile.to_unsafe_h : (raw_profile || {})
        base
      end

      def serialize(profile)
        {
          id: profile.id,
          key: profile.key,
          version: profile.version,
          is_active: profile.is_active,
          name: profile.name,
          description: profile.description,
          profile: profile.profile,
          created_at: profile.created_at,
          updated_at: profile.updated_at
        }
      end
    end
  end
end
