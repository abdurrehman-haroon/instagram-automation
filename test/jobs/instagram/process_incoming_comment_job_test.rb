require "test_helper"

module Instagram
  class ProcessIncomingCommentJobTest < ActiveJob::TestCase
    test "sample comment payload can send a reply" do
      connected_account
      webhook = comment_webhook(text: "price?", comment_id: "comment-send-1")
      sent = false
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) do |comment_id:, reply_text:|
        sent = true
        { "id" => "assistant-comment-1" }
      end

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      assert sent
      comment = InstagramComment.find_by!(comment_id: "comment-send-1")
      assert_equal "comment_reply_sent", comment.status.slug
      assert_equal "commenter-1", comment.instagram_contact.ig_scoped_user_id
      assert_equal "example_commenter", comment.instagram_contact.username
      assert_enqueued_with(job: SyncContactProfileJob, args: [ comment.instagram_contact.id ])
    end

    test "a friend's comment gets no reply" do
      connected_account
      InstagramContact.create!(ig_scoped_user_id: "commenter-1", kind: "personal")

      Comments::Sender.stub(:new, ->(**) { raise "should not reply" }) do
        ProcessIncomingCommentJob.perform_now(comment_webhook(text: "price?", comment_id: "comment-friend-1").id)
      end

      assert_equal "comment_reply_skipped", InstagramComment.find_by!(comment_id: "comment-friend-1").status.slug
    end

    test "short price shorthand comment can send a reply" do
      connected_account
      webhook = comment_webhook(text: "pp", comment_id: "comment-pp-1")
      sent_reply_text = nil
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) do |comment_id:, reply_text:|
        sent_reply_text = reply_text
        { "id" => "assistant-comment-pp-1" }
      end

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-pp-1")
      assert_equal "comment_reply_sent", comment.status.slug
      assert_match "product link", sent_reply_text
    end

    test "short delivery shorthand comment can send a reply" do
      connected_account
      webhook = comment_webhook(text: "dc", comment_id: "comment-dc-1")
      sent_reply_text = nil
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) do |comment_id:, reply_text:|
        sent_reply_text = reply_text
        { "id" => "assistant-comment-dc-1" }
      end

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-dc-1")
      assert_equal "comment_reply_sent", comment.status.slug
      assert_match "city", sent_reply_text
    end

    test "short non-question comment still skips" do
      connected_account
      webhook = comment_webhook(text: "wow", comment_id: "comment-wow-1")
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) { raise "comment reply should not send" }

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-wow-1")
      assert_equal "comment_reply_skipped", comment.status.slug
      assert_equal "non_question_comment", comment.payload["reason"]
    end

    test "human keyword comment is skipped and emails handoff" do
      connected_account
      webhook = comment_webhook(text: "admin se baat karni hai", comment_id: "comment-human-1")
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) { raise "comment reply should not send" }

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-human-1")
      assert_equal "comment_reply_skipped", comment.status.slug
      assert_equal "commenter_requested_human", comment.payload["reason"]
      assert_equal 1, ActionMailer::Base.deliveries.length
    end

    test "missing media context skips and does not call graph" do
      connected_account
      webhook = comment_webhook(text: "price?", comment_id: "comment-no-media", media_id: nil)
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) { raise "comment reply should not send" }

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-no-media")
      assert_equal "comment_reply_skipped", comment.status.slug
      assert_equal "missing_owned_media_context", comment.payload["reason"]
    end

    test "business echo skips and does not call graph" do
      account = connected_account
      webhook = comment_webhook(text: "price?", comment_id: "comment-echo", from_id: account.ig_user_id)
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) { raise "comment reply should not send" }

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-echo")
      assert_equal "comment_reply_skipped", comment.status.slug
      assert_equal "self_authored_comment", comment.payload["reason"]
      assert_nil comment.instagram_contact
    end

    test "comment from existing dm sender reuses contact" do
      connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "shared-user-1", username: "dm_user")
      webhook = comment_webhook(text: "price?", comment_id: "comment-shared-contact", from_id: "shared-user-1", username: "comment_user")
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) do |comment_id:, reply_text:|
        { "id" => "assistant-comment-shared-contact" }
      end

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-shared-contact")
      assert_equal contact.id, comment.instagram_contact_id
      assert_equal "dm_user", contact.reload.username
      assert_enqueued_with(job: SyncContactProfileJob, args: [ contact.id ])
    end

    test "comment from existing named contact does not enqueue profile sync" do
      connected_account
      contact = InstagramContact.create!(ig_scoped_user_id: "named-user-1", username: "named_user", name: "Named User")
      webhook = comment_webhook(text: "price?", comment_id: "comment-named-contact", from_id: "named-user-1", username: "named_user")
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) do |comment_id:, reply_text:|
        { "id" => "assistant-comment-named-contact" }
      end

      assert_no_enqueued_jobs only: SyncContactProfileJob do
        Comments::Sender.stub(:new, ->(**) { fake_replier }) do
          ProcessIncomingCommentJob.perform_now(webhook.id)
        end
      end

      assert_equal contact.id, InstagramComment.find_by!(comment_id: "comment-named-contact").instagram_contact_id
    end

    test "duplicate sent comment skips and does not call graph" do
      connected_account
      InstagramComment.create!(
        comment_id: "comment-duplicate",
        role: "customer",
        status: InstagramComment.status_by_slug!("comment_reply_sent")
      )
      webhook = comment_webhook(text: "price?", comment_id: "comment-duplicate")
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) { raise "comment reply should not send" }

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-duplicate")
      assert_equal "comment_reply_sent", comment.status.slug
      assert_equal "duplicate_comment_reply", comment.payload["reason"]
    end

    test "assistant child comment prevents duplicate graph reply through direct parent id" do
      connected_account
      InstagramComment.create!(
        comment_id: "assistant-direct-duplicate",
        platform_comment_id: "assistant-direct-duplicate",
        parent_comment_id: "comment-direct-duplicate",
        role: "assistant",
        status: InstagramComment.status_by_slug!("comment_reply_sent")
      )
      webhook = comment_webhook(text: "price?", comment_id: "comment-direct-duplicate")
      fake_replier = Object.new
      fake_replier.define_singleton_method(:call) { raise "comment reply should not send" }

      Comments::Sender.stub(:new, ->(**) { fake_replier }) do
        ProcessIncomingCommentJob.perform_now(webhook.id)
      end

      comment = InstagramComment.find_by!(comment_id: "comment-direct-duplicate")
      assert_equal "comment_reply_skipped", comment.status.slug
      assert_equal "duplicate_comment_reply", comment.payload["reason"]
    end

    test "dry run records the planned reply without posting it" do
      connected_account
      webhook = comment_webhook(text: "price?", comment_id: "comment-dry-run")

      with_env("INSTAGRAM_SEND_REPLIES" => "false") do
        MetaGraph::Client.stub(:new, ->(**) { raise "comment reply should not send" }) do
          ProcessIncomingCommentJob.perform_now(webhook.id)
        end
      end

      comment = InstagramComment.find_by!(comment_id: "comment-dry-run")
      assert_equal "comment_reply_skipped", comment.status.slug
      assert_equal "dry_run", comment.skip_reason
      assert_includes comment.reply_text, "DM us"
    end

    private

    def comment_webhook(text:, comment_id:, from_id: "commenter-1", media_id: "media-1", username: "example_commenter")
      event = {
        "from" => { "id" => from_id, "username" => username },
        "comment" => { "id" => comment_id, "text" => text, "from" => { "id" => from_id, "username" => username } }
      }
      event["media"] = { "id" => media_id, "media_product_type" => "FEED" } if media_id

      IncomingWebhook.create!(
        source: "meta_instagram",
        object_type: "instagram",
        event_type: "comment",
        entry_id: "17841400000000000",
        sender_id: from_id,
        message_id: comment_id,
        received_at: Time.current,
        payload: {
          "entry" => { "id" => "17841400000000000" },
          "field" => "comments",
          "event" => event
        }
      )
    end
  end
end
