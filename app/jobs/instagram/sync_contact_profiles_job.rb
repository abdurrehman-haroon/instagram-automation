module Instagram
  class SyncContactProfilesJob < ApplicationJob
    queue_as :default
    sidekiq_options retry: 0

    def perform(cutoff_time = 7.days.ago)
      syncer = ContactProfileSync.new

      InstagramContact.profile_sync_due(cutoff_time).find_each do |contact|
        syncer.call(contact)
      end
    end
  end
end
