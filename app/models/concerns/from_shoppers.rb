# For records that belong to an Instagram contact: the ones that count as business, without the owner's personal chats.
module FromShoppers
  extend ActiveSupport::Concern

  included do
    scope :from_shoppers, -> { where(instagram_contact_id: InstagramContact.shoppers.select(:id)) }
  end
end
