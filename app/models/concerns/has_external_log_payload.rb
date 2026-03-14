module HasExternalLogPayload
  extend ActiveSupport::Concern

  included do
    belongs_to :external_log, optional: true
    after_commit :persist_external_log_payload!, on: %i[create update]
  end

  def payload
    return staged_payload if instance_variable_defined?(:@staged_payload)

    external_log&.payload || {}
  end

  def payload=(value)
    @staged_payload = normalize_external_log_payload(value)
  end

  private

  def persist_external_log_payload!
    return unless instance_variable_defined?(:@staged_payload)
    return unless persisted?

    data = staged_payload
    remove_instance_variable(:@staged_payload)

    log = external_log || build_external_log_record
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

  def staged_payload
    @staged_payload || {}
  end

  def build_external_log_record
    ExternalLog.find_or_initialize_by(loggable: self).tap do |log|
      log.loggable = self
    end
  end
end
