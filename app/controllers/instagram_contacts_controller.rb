class InstagramContactsController < ApplicationController
  before_action :set_contact, only: %i[show update]

  def index
    @instagram_contacts = InstagramContact.left_joins(:instagram_conversations).includes(:instagram_conversations)
    if params[:q].present?
      query = "%#{params[:q].strip}%"
      @instagram_contacts = @instagram_contacts.where(
        "instagram_contacts.name ILIKE :q OR instagram_contacts.username ILIKE :q OR instagram_contacts.phone_number ILIKE :q OR instagram_contacts.city ILIKE :q OR instagram_contacts.ig_scoped_user_id ILIKE :q",
        q: query
      )
    end
    @instagram_contacts = @instagram_contacts.where("instagram_contacts.phone_number IS NULL OR instagram_contacts.phone_number = ''") if params[:missing_phone] == "1"
    @instagram_contacts = @instagram_contacts.where("instagram_contacts.city IS NULL OR instagram_contacts.city = ''") if params[:missing_city] == "1"
    @instagram_contacts = @instagram_contacts.where("instagram_contacts.last_seen_at >= ?", 7.days.ago) if params[:seen_recently] == "1"
    @instagram_contacts = @instagram_contacts.order(last_seen_at: :desc, updated_at: :desc).limit(200)
  end

  def show
    @conversations = @instagram_contact.instagram_conversations.includes(:status, :disposition).recent_first
    @messages = @instagram_contact.instagram_messages.recent_first.limit(100)
  end

  def update
    if @instagram_contact.update(contact_params)
      redirect_to instagram_contact_path(@instagram_contact), notice: "Contact updated."
    else
      @conversations = @instagram_contact.instagram_conversations.includes(:status, :disposition).recent_first
      @messages = @instagram_contact.instagram_messages.recent_first.limit(100)
      render :show, status: :unprocessable_entity
    end
  end

  private

  def set_contact
    @instagram_contact = InstagramContact.find(params[:id])
  end

  def contact_params
    params.require(:instagram_contact).permit(:name, :phone_number, :city)
  end
end
