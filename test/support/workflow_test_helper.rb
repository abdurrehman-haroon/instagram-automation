module WorkflowTestHelper
  def ensure_workflow_catalog!
    ensure_conversation_statuses!
    ensure_message_statuses!
  end

  def create_connected_account!(email: "owner@example.com")
    InstagramAccount.singleton.tap do |account|
      account.update!(
        ig_user_id: "ig_test_account",
        access_token: "test-access-token",
        email: email
      )
    end
  end

  def create_contact_and_conversation!(ig_scoped_user_id: "customer_1")
    ensure_workflow_catalog!
    contact = InstagramContact.create!(ig_scoped_user_id: ig_scoped_user_id)
    conversation = InstagramConversation.create!(
      instagram_contact: contact,
      started_at: Time.current,
      last_message_at: Time.current
    )
    [contact, conversation]
  end

  def create_customer_message(conversation:, contact:, content: nil, payload: {}, received_at: Time.current, platform_message_id: nil)
    InstagramMessage.create!(
      instagram_contact: contact,
      instagram_conversation: conversation,
      direction: "inbound",
      role: "customer",
      platform_message_id: platform_message_id || SecureRandom.hex(8),
      content: content,
      payload: payload,
      status: Status.for_model("InstagramMessage").find_by!(slug: "message_received"),
      received_at: received_at,
      sent_at: received_at
    )
  end

  private

  def ensure_conversation_statuses!
    active = ensure_status!(
      statusable_type: "InstagramConversation",
      slug: "active",
      name: "Active",
      position: 10,
      requires_disposition: true
    )
    %w[general greeting faq product_inquiry pricing_request financing_request location_request human_request complaint].each_with_index do |slug, index|
      ensure_disposition!(active, slug: slug, name: slug.titleize, position: index + 1)
    end

    closed = ensure_status!(
      statusable_type: "InstagramConversation",
      slug: "closed",
      name: "Closed",
      position: 20,
      requires_disposition: true
    )
    ensure_disposition!(closed, slug: "resolved", name: "Resolved", position: 1)
    ensure_disposition!(closed, slug: "spam", name: "Spam", position: 2)
  end

  def ensure_message_statuses!
    ensure_status!(
      statusable_type: "InstagramMessage",
      slug: "message_received",
      name: "Message Received",
      position: 10,
      requires_disposition: false
    )
    ensure_status!(
      statusable_type: "InstagramMessage",
      slug: "message_sent",
      name: "Message Sent",
      position: 20,
      requires_disposition: false
    )
    ensure_status!(
      statusable_type: "InstagramMessage",
      slug: "message_draft",
      name: "Message Draft",
      position: 30,
      requires_disposition: false
    )
    failed = ensure_status!(
      statusable_type: "InstagramMessage",
      slug: "message_failed",
      name: "Message Failed",
      position: 40,
      requires_disposition: true
    )
    %w[permission_error token_error rate_limit network_error unknown_error].each_with_index do |slug, index|
      ensure_disposition!(failed, slug: slug, name: slug.titleize, position: index + 1)
    end
  end

  def ensure_status!(statusable_type:, slug:, name:, position:, requires_disposition:)
    Status.find_or_create_by!(statusable_type: statusable_type, slug: slug) do |status|
      status.name = name
      status.position = position
      status.requires_disposition = requires_disposition
    end
  end

  def ensure_disposition!(status, slug:, name:, position:)
    status.dispositions.find_or_create_by!(slug: slug) do |disposition|
      disposition.name = name
      disposition.position = position
      disposition.is_active = true
    end
  end
end
