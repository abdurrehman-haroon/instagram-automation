require "test_helper"

module Instagram
  class SyncContactProfilesJobTest < ActiveJob::TestCase
    test "syncs contacts older than cutoff only" do
      old_contact = InstagramContact.create!(ig_scoped_user_id: "old-profile-user")
      recent_contact = InstagramContact.create!(ig_scoped_user_id: "recent-profile-user")
      old_contact.update_column(:updated_at, 8.days.ago)
      recent_contact.update_column(:updated_at, 1.day.ago)
      synced_ids = []
      fake_syncer = Object.new
      fake_syncer.define_singleton_method(:call) { |contact| synced_ids << contact.id }

      ContactProfileSync.stub(:new, -> { fake_syncer }) do
        SyncContactProfilesJob.perform_now(7.days.ago)
      end

      assert_equal [ old_contact.id ], synced_ids
    end
  end
end
