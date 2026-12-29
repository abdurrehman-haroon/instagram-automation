require "test_helper"

class InstagramConversationsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_account
  end

  test "show displays lead identity without recent comments block" do
    contact = InstagramContact.create!(ig_scoped_user_id: "conversation-contact", username: "buyer_user")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)

    get admin_instagram_conversation_path(conversation)

    assert_response :success
    assert_includes response.body, "conversation-contact"
    assert_includes response.body, "@buyer_user"
    assert_not_includes response.body, "Recent Comments"
  end

  test "show lists the open lead's items, and the summary can be corrected" do
    conversation = create_conversation!
    lead = conversation.open_lead!
    lead.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation, number: 1,
      source: "link", order_type: "custom", name: "Matte Lipstick", url: "https://shop.example.co.uk/lipstick", price: 34, currency: "GBP", status: "wants")

    get admin_instagram_conversation_path(conversation)

    assert_includes response.body, "Matte Lipstick"
    assert_includes response.body, "£34.00"
    assert_includes response.body, "incl. £5.67 UK VAT"
    assert_select "a[href=?]", admin_lead_path(lead)

    patch update_summary_admin_instagram_conversation_path(conversation), params: { instagram_conversation: { summary: "Team quoted Rs 9,000." } }
    assert_equal "Team quoted Rs 9,000.", conversation.reload.summary
  end

  test "show lists the newest message at the bottom" do
    contact = InstagramContact.create!(ig_scoped_user_id: "ordered-conversation-contact")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)
    old_message = create_message!(
      conversation: conversation,
      content: "oldest visible message",
      received_at: 2.hours.ago
    )
    new_message = create_message!(
      conversation: conversation,
      content: "latest visible message",
      received_at: 1.hour.ago
    )

    get admin_instagram_conversation_path(conversation)

    assert_response :success
    assert response.body.index(new_message.content) > response.body.index(old_message.content)
  end

  test "show labels replies that were not sent" do
    contact = InstagramContact.create!(ig_scoped_user_id: "failed-reply-contact")
    conversation = InstagramConversation.create!(instagram_contact: contact, last_message_at: Time.current)
    message = create_message!(conversation: conversation, content: "reply that failed", received_at: 1.hour.ago)
    get admin_instagram_conversation_path(conversation)
    assert_not_includes response.body, "Not sent"

    failed = InstagramMessage.status_by_slug!("message_failed")
    message.update!(direction: "outbound", role: "assistant", status: failed, disposition: failed.dispositions.find_by!(slug: "token_error"))
    get admin_instagram_conversation_path(conversation)

    assert_response :success
    assert_includes response.body, "Not sent: #{message.disposition.name}"
  end

  test "pages warn when the Instagram connection is broken" do
    get admin_root_path
    assert_not_includes response.body, "Reconnect Instagram"

    InstagramAccount.singleton.update!(connection_error: "token has expired")
    get admin_root_path

    assert_includes response.body, "Reconnect Instagram"
  end

  test "admin can disconnect Instagram" do
    get admin_instagram_settings_path
    assert_includes response.body, "Disconnect"

    delete admin_instagram_settings_path

    assert_redirected_to admin_instagram_settings_path
    assert_not InstagramAccount.singleton.connected?
    follow_redirect!
    assert_includes response.body, "Connect with a token"
  end

  test "show displays a voice note's transcript and recording, or why it wasn't transcribed" do
    conversation = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "voice-contact"), last_message_at: Time.current)
    audio = { "message" => { "attachments" => [ { "type" => "audio", "payload" => { "url" => "https://cdn.example.com/voice.mp4" } } ] } }
    heard = create_dm!(conversation, :customer, nil, payload: audio.merge("voice_note" => { "status" => "transcribed", "model" => "whisper-large-v3-turbo" }))
    heard.update!(voice_transcript: "main Multan se hoon")
    create_dm!(conversation, :customer, nil, payload: audio.merge("voice_note" => { "status" => "too_large" }))

    get admin_instagram_conversation_path(conversation)

    assert_response :success
    assert_includes response.body, "main Multan se hoon"
    assert_includes response.body, "whisper-large-v3-turbo"
    assert_includes response.body, "Not transcribed: too large"
    assert_select "a[href=?]", "https://cdn.example.com/voice.mp4", text: "Play recording"
  end

  test "the list can show only chats with a given message type, and each message shows its type" do
    voice_chat = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "type-voice", username: "voice_sender"), last_message_at: Time.current)
    text_chat = InstagramConversation.create!(instagram_contact: InstagramContact.create!(ig_scoped_user_id: "type-text", username: "text_sender"), last_message_at: Time.current)
    create_dm!(voice_chat, :customer, nil).update!(message_type: "voice_note")
    create_dm!(text_chat, :customer, "hi")

    get admin_instagram_conversations_path(message_type: "voice_note")
    assert_includes response.body, "voice_sender"
    assert_not_includes response.body, "text_sender"

    get admin_instagram_conversation_path(voice_chat)
    assert_includes response.body, "Voice note"
  end

  test "show displays reactions and photo descriptions" do
    conversation = create_conversation!
    conversation.open_lead!.customer_items.create!(instagram_contact: conversation.instagram_contact, instagram_conversation: conversation,
      number: 1, source: "screenshot", name: "Handbag", description: "Red leather handbag")
    create_dm!(conversation, :assistant, "Would you like it?").update!(reaction: "❤️")

    get admin_instagram_conversation_path(conversation)

    assert_includes response.body, "Red leather handbag"
    assert_includes response.body, "Customer reacted ❤️"
  end

  private

  def create_message!(conversation:, content:, received_at:)
    InstagramMessage.create!(
      instagram_contact: conversation.instagram_contact,
      instagram_conversation: conversation,
      direction: "inbound",
      role: "customer",
      platform_message_id: "mid-#{SecureRandom.hex(4)}",
      content: content,
      status: InstagramMessage.status_by_slug!("message_received"),
      received_at: received_at
    )
  end
end
