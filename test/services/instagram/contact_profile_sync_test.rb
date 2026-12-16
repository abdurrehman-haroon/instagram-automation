require "test_helper"

module Instagram
  class ContactProfileSyncTest < ActiveSupport::TestCase
    test "sync stores returned name in contact and payload" do
      account = connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "profile-user")
      new_client = lambda do |access_token:|
        raise "wrong token" unless access_token == "account-token"

        FakeClient.new
      end

      result = MetaGraph::Client.stub(:new, new_client) { ContactProfileSync.new(account: account).call(contact) }

      assert_equal :synced, result
      assert_equal "Profile Name", contact.reload.name
      assert_equal "profile-user", contact.payload.dig("profile_lookup", "id")
    end

    test "sync fails softly on graph errors" do
      connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "profile-user-error")

      result = MetaGraph::Client.stub(:new, ->(**) { ErrorClient.new }) { ContactProfileSync.new.call(contact) }

      assert_equal :failed, result
    end

    FakeClient = Class.new do
      def get(path, query:)
        raise "wrong path" unless path == "/profile-user"
        raise "wrong fields" unless query == { fields: "id,name" }

        { "id" => "profile-user", "name" => "Profile Name" }
      end
    end

    ErrorClient = Class.new do
      def get(_path, query:)
        raise MetaGraph::Error, "profile unavailable"
      end
    end
  end
end
