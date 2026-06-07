require "test_helper"

module Instagram
  class SyncContactProfileJobTest < ActiveJob::TestCase
    test "syncs a single contact" do
      contact = InstagramContact.create!(ig_scoped_user_id: "single-sync-user")
      synced_ids = []
      fake_syncer = Object.new
      fake_syncer.define_singleton_method(:call) { |record| synced_ids << record.id }

      ContactProfileSync.stub(:new, -> { fake_syncer }) do
        SyncContactProfileJob.perform_now(contact.id)
      end

      assert_equal [ contact.id ], synced_ids
    end

    test "ignores missing contact" do
      fake_syncer = Object.new
      fake_syncer.define_singleton_method(:call) { raise "should not sync" }

      ContactProfileSync.stub(:new, -> { fake_syncer }) do
        SyncContactProfileJob.perform_now(-1)
      end

      assert true
    end

    test "without contact id syncs contacts older than cutoff only" do
      old_contact = InstagramContact.create!(ig_scoped_user_id: "old-profile-user")
      recent_contact = InstagramContact.create!(ig_scoped_user_id: "recent-profile-user")
      old_contact.update_column(:updated_at, 8.days.ago)
      recent_contact.update_column(:updated_at, 1.day.ago)
      synced_ids = []
      fake_syncer = Object.new
      fake_syncer.define_singleton_method(:call) { |contact| synced_ids << contact.id }

      ContactProfileSync.stub(:new, -> { fake_syncer }) do
        SyncContactProfileJob.perform_now(nil, 7.days.ago)
      end

      assert_equal [ old_contact.id ], synced_ids
    end
  end
end
