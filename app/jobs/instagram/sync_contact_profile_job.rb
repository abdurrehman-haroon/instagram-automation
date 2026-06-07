module Instagram
  class SyncContactProfileJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0

    def perform(contact_id = nil, cutoff_time = 7.days.ago)
      return sync_due_contacts(cutoff_time) if contact_id.blank?

      contact = InstagramContact.find_by(id: contact_id)
      return unless contact

      ContactProfileSync.new.call(contact)
    end

    private

    def sync_due_contacts(cutoff_time)
      syncer = ContactProfileSync.new

      InstagramContact.profile_sync_due(cutoff_time).find_each do |contact|
        syncer.call(contact)
      end
    end
  end
end
