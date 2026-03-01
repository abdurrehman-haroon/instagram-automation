class Status < ApplicationRecord
  CATALOG_ID = 0

  belongs_to :statusable, polymorphic: true, optional: true
  has_many :dispositions, -> { where(is_active: true).order(:position, :id) }, dependent: :destroy
  has_many :status_transitions_as_from, class_name: "StatusTransition", foreign_key: :from_status_id, dependent: :restrict_with_exception, inverse_of: :from_status
  has_many :status_transitions_as_to, class_name: "StatusTransition", foreign_key: :to_status_id, dependent: :restrict_with_exception, inverse_of: :to_status

  validates :name, presence: true
  validates :slug, presence: true, uniqueness: { scope: %i[statusable_type statusable_id] }
  validates :position, numericality: { only_integer: true }
  validates :requires_disposition, inclusion: { in: [true, false] }

  scope :for_owner, ->(owner) { where(statusable: owner) }
  scope :for_model, ->(model_name) { where(statusable_type: model_name.to_s, statusable_id: CATALOG_ID) }

  def self.fetch_for_owner!(owner:, slug:)
    catalog_scope(catalog_from_owner(owner)).find_by!(slug: slug.to_s)
  end

  def self.fetch_for_model!(model_name:, slug:)
    for_model(model_name).find_by!(slug: slug.to_s)
  end

  def self.catalog_for_model(model_name)
    { type: model_name.to_s, id: CATALOG_ID }
  end

  def self.catalog_from_owner(owner)
    if owner.is_a?(Hash)
      type = owner[:type] || owner["type"]
      id = owner[:id] || owner["id"] || CATALOG_ID
      return { type: type.to_s, id: id.to_i }
    end

    { type: owner.class.base_class.name, id: owner.id.to_i }
  end

  def self.catalog_scope(catalog)
    where(statusable_type: catalog.fetch(:type), statusable_id: catalog.fetch(:id))
  end

  def self.ensure_conversation_defaults_for!(owner: catalog_for_model("InstagramConversation"))
    catalog = catalog_from_owner(owner)
    active = upsert_status!(
      catalog: catalog,
      slug: "active",
      name: "Active",
      position: 10,
      requires_disposition: true
    )
    closed = upsert_status!(
      catalog: catalog,
      slug: "closed",
      name: "Closed",
      position: 20,
      requires_disposition: true
    )

    active_rows = [
      ["General", "general", 10],
      ["Greeting", "greeting", 20],
      ["FAQ", "faq", 30],
      ["Product Inquiry", "product_inquiry", 40],
      ["Pricing Request", "pricing_request", 50],
      ["Financing Request", "financing_request", 60],
      ["Location Request", "location_request", 70],
      ["Human Request", "human_request", 80],
      ["Complaint", "complaint", 90]
    ]
    closed_rows = [
      ["Resolved", "resolved", 10],
      ["Spam", "spam", 20],
      ["No Response", "no_response", 30]
    ]

    ensure_dispositions!(active, active_rows)
    ensure_dispositions!(closed, closed_rows)
    disable_missing_dispositions!(active, active_rows)
    disable_missing_dispositions!(closed, closed_rows)

    active
  end

  def self.ensure_message_defaults_for!(owner: catalog_for_model("InstagramMessage"))
    catalog = catalog_from_owner(owner)
    received = upsert_status!(
      catalog: catalog,
      slug: "message_received",
      name: "Message Received",
      position: 110,
      requires_disposition: false
    )
    sent = upsert_status!(
      catalog: catalog,
      slug: "message_sent",
      name: "Message Sent",
      position: 120,
      requires_disposition: false
    )
    failed = upsert_status!(
      catalog: catalog,
      slug: "message_failed",
      name: "Message Failed",
      position: 130,
      requires_disposition: true
    )
    draft = upsert_status!(
      catalog: catalog,
      slug: "message_draft",
      name: "Message Draft",
      position: 140,
      requires_disposition: false
    )

    failed_rows = [
      ["Permission Error", "permission_error", 10],
      ["Token Error", "token_error", 20],
      ["Rate Limit", "rate_limit", 30],
      ["Network Error", "network_error", 40],
      ["Unknown Error", "unknown_error", 50]
    ]
    ensure_dispositions!(failed, failed_rows)
    disable_missing_dispositions!(failed, failed_rows)
    disable_missing_dispositions!(received, [])
    disable_missing_dispositions!(sent, [])
    disable_missing_dispositions!(draft, [])

    received
  end

  def self.ensure_dispositions!(status, rows)
    rows.each do |name, slug, position|
      disposition = Disposition.find_or_initialize_by(status: status, slug: slug)
      disposition.name = name
      disposition.position = position
      disposition.is_active = true
      disposition.save! if disposition.new_record? || disposition.changed?
    end
  end

  def self.disable_missing_dispositions!(status, rows)
    allowed_slugs = rows.map { |_name, slug, _position| slug }
    Disposition.where(status: status).where.not(slug: allowed_slugs).update_all(is_active: false, updated_at: Time.current)
  end

  def self.upsert_status!(catalog:, slug:, name:, position:, requires_disposition:)
    status = find_or_initialize_by(
      statusable_type: catalog.fetch(:type),
      statusable_id: catalog.fetch(:id),
      slug: slug
    )
    status.name = name
    status.position = position
    status.requires_disposition = requires_disposition
    status.save! if status.new_record? || status.changed?
    status
  end
end
