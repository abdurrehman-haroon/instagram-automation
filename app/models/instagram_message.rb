class InstagramMessage < ApplicationRecord
  include ActsAsStatusable

  belongs_to :instagram_contact
  belongs_to :instagram_conversation
  belongs_to :incoming_webhook, optional: true
  belongs_to :external_log, optional: true
  has_one :instagram_message_llm_metadata, dependent: :destroy

  enum :direction, {
    inbound: "inbound",
    outbound: "outbound"
  }, validate: true

  enum :role, {
    customer: "customer",
    assistant: "assistant",
    human: "human",
    system: "system"
  }, validate: true

  validates :direction, presence: true
  validates :role, presence: true

  after_commit :persist_external_log_payload_blob!, on: %i[create update]

  scope :recent_first, -> { order(Arel.sql("COALESCE(received_at, sent_at) DESC"), created_at: :desc) }
  scope :customer_messages, -> { where(role: :customer) }
  scope :assistant_messages, -> { where(role: :assistant) }

  def payload
    return read_attribute(:payload) || {} if has_attribute?(:payload) && !has_external_log_reference?

    payload_blob.fetch("payload", {})
  end

  def payload=(value)
    if has_attribute?(:payload) && !has_external_log_reference?
      write_attribute(:payload, normalize_payload_value(value))
      return
    end

    blob = payload_blob
    blob["payload"] = normalize_payload_value(value)
    @pending_external_log_payload_blob = blob
  end

  def raw_payload
    return read_attribute(:raw_payload) || {} if has_attribute?(:raw_payload) && !has_external_log_reference?

    payload_blob.fetch("raw_payload", {})
  end

  def raw_payload=(value)
    if has_attribute?(:raw_payload) && !has_external_log_reference?
      write_attribute(:raw_payload, normalize_payload_value(value))
      return
    end

    blob = payload_blob
    blob["raw_payload"] = normalize_payload_value(value)
    @pending_external_log_payload_blob = blob
  end

  def summary
    content.presence || raw_payload.dig("message", "text").presence || "message"
  end

  def timestamp
    received_at || sent_at || created_at
  end

  def llm_metadata
    instagram_message_llm_metadata&.payload || {}
  end

  def llm_metadata=(value)
    record = instagram_message_llm_metadata || build_instagram_message_llm_metadata
    record.payload = value || {}
  end

  private

  def default_status_slug_for_statusable
    "message_received"
  end

  def status_catalog_owner_for_statusable
    Status.catalog_for_model(self.class.base_class.name)
  end

  def ensure_status_catalog_for_statusable!(owner)
    Status.ensure_message_defaults_for!(owner: owner)
  end

  def payload_blob
    if instance_variable_defined?(:@pending_external_log_payload_blob)
      @pending_external_log_payload_blob || {}
    else
      external_log&.payload || {}
    end
  end

  def persist_external_log_payload_blob!
    return unless instance_variable_defined?(:@pending_external_log_payload_blob)
    return unless persisted?
    return unless has_external_log_reference?

    data = @pending_external_log_payload_blob || {}
    remove_instance_variable(:@pending_external_log_payload_blob)

    log = external_log || ExternalLog.find_or_initialize_by(loggable: self)
    log.loggable = self
    log.payload = data
    log.save!

    update_column(:external_log_id, log.id) if external_log_id != log.id
  end

  def normalize_payload_value(value)
    case value
    when nil then {}
    when Hash then value
    else
      value.respond_to?(:as_json) ? value.as_json : { "value" => value.to_s }
    end
  end

  def has_external_log_reference?
    has_attribute?(:external_log_id)
  end
end
