# An item a customer asked about: a link, one of our posts, a screenshot or a description.
# Its number is how the AI and the team refer to it within the lead.
class CustomerItem < ApplicationRecord
  include DetailSources
  self.sourced_details = %w[name variant quantity price]

  SOURCES = %w[link our_post screenshot description].freeze
  ORDER_TYPES = %w[custom in_stock unknown].freeze
  STATUSES = %w[asked wants declined ordered].freeze
  CURRENCIES = %w[GBP PKR].freeze
  VAT_RATE = BigDecimal("0.20")

  belongs_to :instagram_contact
  belongs_to :instagram_conversation
  belongs_to :lead, optional: true, inverse_of: :customer_items
  belongs_to :first_message, class_name: "InstagramMessage", optional: true

  validates :number, numericality: { only_integer: true, greater_than: 0 }
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validates :source, inclusion: { in: SOURCES }
  validates :order_type, inclusion: { in: ORDER_TYPES }
  validates :status, inclusion: { in: STATUSES }
  validates :currency, inclusion: { in: CURRENCIES }, allow_nil: true
  validates :price, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true

  before_validation :set_vat

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def wants?
    status == "wants"
  end

  # The team can't tell which exact item this is until they have its page. A price in rupees is from one of our own posts.
  def needs_link?
    source.in?(%w[screenshot description]) && url.blank? && media_id.blank? && order_type != "in_stock" && currency != "PKR"
  end

  def label
    name.presence || url.presence || (media_id && "our post #{media_id}") || "Item #{number}"
  end

  def price_text
    return if price.nil?

    amount = format("%.2f", price)
    currency == "GBP" ? "£#{amount}" : "Rs #{price.to_i.to_fs(:delimited)}"
  end

  private

  # UK prices include 20% VAT, which the customer pays.
  def set_vat
    self.vat = currency == "GBP" && price ? (price * VAT_RATE / (1 + VAT_RATE)).round(2) : nil
  end
end
