# Keeps a record's raw data (Meta's payloads, what the AI returned) in external_logs, one row per kind.
# Any model can include this; its table needs no column, because the log points at the record.
# Data assigned before the record is saved is written once the transaction commits.
module HasExternalLogPayload
  extend ActiveSupport::Concern

  included do
    has_many :external_logs, as: :loggable
    after_commit :save_staged_logs, on: %i[create update]
  end

  def payload
    log_data("payload")
  end

  def payload=(value)
    stage_log("payload", value)
  end

  private

  def log_data(kind)
    return staged_logs[kind] if staged_logs.key?(kind)

    external_logs.find { |log| log.kind == kind }&.payload || {}
  end

  def stage_log(kind, value)
    staged_logs[kind] = value.respond_to?(:as_json) ? value.as_json || {} : {}
  end

  def staged_logs
    @staged_logs ||= {}
  end

  def save_staged_logs
    return if staged_logs.empty?

    logs = staged_logs
    @staged_logs = {}
    logs.each { |kind, data| ExternalLog.find_or_initialize_by(loggable: self, kind: kind).update!(payload: data) }
    external_logs.reset
  end
end
