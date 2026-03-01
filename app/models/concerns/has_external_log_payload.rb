module HasExternalLogPayload
  extend ActiveSupport::Concern

  included do
    belongs_to :external_log, optional: true
    after_commit :persist_external_log_payload!, on: %i[create update]
  end

  def payload
    return read_attribute(:payload) || {} if has_attribute?(:payload) && !has_external_log_reference?
    return @pending_external_log_payload || {} if instance_variable_defined?(:@pending_external_log_payload)

    external_log&.payload || {}
  end

  def payload=(value)
    if has_attribute?(:payload) && !has_external_log_reference?
      write_attribute(:payload, normalize_external_log_payload(value))
      return
    end

    @pending_external_log_payload = normalize_external_log_payload(value)
  end

  private

  def persist_external_log_payload!
    return unless instance_variable_defined?(:@pending_external_log_payload)
    return unless persisted?
    return unless has_external_log_reference?

    data = @pending_external_log_payload || {}
    remove_instance_variable(:@pending_external_log_payload)

    log = external_log || ExternalLog.find_or_initialize_by(loggable: self)
    log.loggable = self
    log.payload = data
    log.save!

    update_column(:external_log_id, log.id) if external_log_id != log.id
  end

  def normalize_external_log_payload(value)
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
