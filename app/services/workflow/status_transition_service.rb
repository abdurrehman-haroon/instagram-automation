module Workflow
  class StatusTransitionService
    attr_reader :record, :target_status, :target_disposition, :actor, :notes

    def initialize(record:, target_status:, target_disposition: nil, actor: nil, notes: nil)
      @record = record
      @target_status = target_status
      @target_disposition = target_disposition
      @actor = actor
      @notes = notes
    end

    def call
      ActiveRecord::Base.transaction do
        status = resolve_status!
        disposition = resolve_disposition!(status)

        from_status = record.status
        from_disposition = record.disposition

        Workflow::DirectStatusUpdateGuard.allow do
          record.update!(status: status, disposition: disposition)
        end

        StatusTransition.create!(
          statusable: record,
          from_status: from_status,
          to_status: status,
          from_disposition: from_disposition,
          to_disposition: disposition,
          changed_by_id: actor&.id,
          notes: notes
        )
      end

      record
    end

    private

    def resolve_status!
      if target_status.is_a?(Status)
        ensure_status_owner!(target_status)
        return target_status
      end

      slug = target_status.to_s
      owner = status_owner
      Status.fetch_for_owner!(owner: owner, slug: slug)
    end

    def resolve_disposition!(status)
      return nil if target_disposition.blank?

      disposition = if target_disposition.is_a?(Disposition)
        target_disposition
      else
        status.dispositions.active.find_by!(slug: target_disposition.to_s)
      end

      if disposition.status_id != status.id
        raise ArgumentError, "Disposition does not belong to target status"
      end

      disposition
    end

    def status_owner
      if record.status.present?
        return {
          type: record.status.statusable_type,
          id: record.status.statusable_id
        }
      end
      if record.respond_to?(:status_catalog_owner_for_statusable, true)
        return record.send(:status_catalog_owner_for_statusable)
      end

      record
    end

    def ensure_status_owner!(status)
      owner_catalog = Status.catalog_from_owner(status_owner)
      return if status.statusable_type == owner_catalog[:type] && status.statusable_id == owner_catalog[:id]

      raise ArgumentError, "Target status does not belong to the status owner"
    end
  end
end
