module Api
  class InstagramContactsController < ApplicationController
    # API endpoints must be callable by non-browser clients.
    allow_browser versions: :all
    skip_forgery_protection

    def index
      limit = sanitized_limit
      contacts = InstagramContact
        .includes(:instagram_conversations, :instagram_messages)
        .recent_first
        .limit(limit)

      render_success_response(
        data: {
          instagram_contacts: contacts.map { |contact| serialize_contact(contact) }
        },
        meta: {
          count: contacts.size,
          limit: limit
        }
      )
    end

    def show
      contact = InstagramContact.includes(:instagram_conversations, :instagram_messages).find(params[:id])

      render_success_response(
        data: {
          instagram_contact: serialize_contact(contact)
        }
      )
    end

    def create
      contact = InstagramContact.create!(contact_params)

      render_success_response(
        data: {
          instagram_contact: serialize_contact(contact)
        },
        message: "Instagram contact created",
        status: :created
      )
    end

    private

    def contact_params
      params.require(:instagram_contact).permit(
        :ig_scoped_user_id,
        :username,
        :name,
        :profile_picture_url,
        :last_seen_at
      )
    end

    def sanitized_limit
      raw = params[:limit].to_i
      return 50 if raw <= 0

      [raw, 200].min
    end

    def serialize_contact(contact)
      {
        id: contact.id,
        ig_scoped_user_id: contact.ig_scoped_user_id,
        username: contact.username,
        name: contact.name,
        profile_picture_url: contact.profile_picture_url,
        last_seen_at: contact.last_seen_at,
        conversations_count: contact.instagram_conversations.size,
        messages_count: contact.instagram_messages.size,
        created_at: contact.created_at,
        updated_at: contact.updated_at
      }
    end
  end
end
