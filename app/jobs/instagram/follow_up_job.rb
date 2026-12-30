module Instagram
  # One fixed message to a customer who went quiet after showing interest. Booked by Dms::ProcessAiTurn after each reply.
  class FollowUpJob < ApplicationJob
    include RetriesThenAlerts

    queue_as :default
    sidekiq_options retry: 0

    MESSAGES = {
      "english" => {
        "phone_and_city" => "Just checking in, are you still interested? Send your WhatsApp number and city whenever you're ready, and our team will take it from there.",
        "phone" => "Just checking in, are you still interested? Send your WhatsApp number whenever you're ready, and our team will take it from there.",
        "city" => "Just checking in, are you still interested? Tell us your city whenever you're ready, and our team will take it from there.",
        "address" => "Just checking in, are you still interested? Send your full delivery address whenever you're ready, and our team will take it from there.",
        "nothing" => "Just checking in, are you still interested? Our team is happy to help whenever you're ready."
      },
      "roman_urdu" => {
        "phone_and_city" => "Bas check kar rahe thay, kya aap abhi bhi interested hain? Jab ready hon apna WhatsApp number aur shehar bhej dein, hamari team aage dekh legi.",
        "phone" => "Bas check kar rahe thay, kya aap abhi bhi interested hain? Jab ready hon apna WhatsApp number bhej dein, hamari team aage dekh legi.",
        "city" => "Bas check kar rahe thay, kya aap abhi bhi interested hain? Jab ready hon apna shehar bata dein, hamari team aage dekh legi.",
        "address" => "Bas check kar rahe thay, kya aap abhi bhi interested hain? Jab ready hon apna poora delivery address bhej dein, hamari team aage dekh legi.",
        "nothing" => "Bas check kar rahe thay, kya aap abhi bhi interested hain? Jab ready hon hamari team madad ke liye hazir hai."
      },
      "urdu" => {
        "phone_and_city" => "صرف یاد دہانی کے لیے، کیا آپ اب بھی دلچسپی رکھتے ہیں؟ جب تیار ہوں تو اپنا واٹس ایپ نمبر اور شہر بھیج دیں، ہماری ٹیم آگے دیکھ لے گی۔",
        "phone" => "صرف یاد دہانی کے لیے، کیا آپ اب بھی دلچسپی رکھتے ہیں؟ جب تیار ہوں تو اپنا واٹس ایپ نمبر بھیج دیں، ہماری ٹیم آگے دیکھ لے گی۔",
        "city" => "صرف یاد دہانی کے لیے، کیا آپ اب بھی دلچسپی رکھتے ہیں؟ جب تیار ہوں تو اپنا شہر بتا دیں، ہماری ٹیم آگے دیکھ لے گی۔",
        "address" => "صرف یاد دہانی کے لیے، کیا آپ اب بھی دلچسپی رکھتے ہیں؟ جب تیار ہوں تو اپنا پورا ڈیلیوری ایڈریس بھیج دیں، ہماری ٹیم آگے دیکھ لے گی۔",
        "nothing" => "صرف یاد دہانی کے لیے، کیا آپ اب بھی دلچسپی رکھتے ہیں؟ جب آپ تیار ہوں، ہماری ٹیم مدد کے لیے حاضر ہے۔"
      }
    }.freeze

    # reply_id is the bot reply this follow-up comes after. Anything newer in the chat cancels it.
    def perform(conversation_id, reply_id)
      conversation = InstagramConversation.find_by(id: conversation_id)
      return if conversation.nil?

      settings = DmSetting.current
      conversation.with_lock do
        next unless due?(conversation, reply_id, settings)

        send_at = after_quiet_hours(settings)
        if send_at > Time.current
          # Waiting past the quiet hours must still leave time inside Meta's window.
          next if send_at >= window_closes_at(conversation)

          self.class.set(wait_until: send_at).perform_later(conversation_id, reply_id)
          next
        end

        Dms::Sender.new(conversation: conversation).call(
          reply_text: message_for(conversation.instagram_contact),
          metadata: { "follow_up" => true },
          message_type: "follow_up"
        )
        conversation.update!(follow_up_sent_at: Time.current)
      end
    end

    private

    def due?(conversation, reply_id, settings)
      return false unless settings.follow_up_enabled
      return false if conversation.instagram_contact.personal?
      return false if conversation.handoff_active? || conversation.follow_up_sent_at.present?
      return false if conversation.refused.any? || conversation.stage == "ready_for_human" || conversation.inappropriate_quiet?
      return false if conversation.instagram_messages.not_failed.maximum(:id) != reply_id

      Time.current < window_closes_at(conversation)
    end

    def window_closes_at(conversation)
      last_customer = conversation.instagram_messages.inbound_scope.customer_scope.order(:id).last
      return Time.current if last_customer.nil?

      last_customer.best_timestamp + InstagramConversation::REPLY_WINDOW
    end

    # The earliest time outside the quiet hours, in the business's time zone.
    def after_quiet_hours(settings)
      now = Time.current.in_time_zone(settings.time_zone)
      quiet_from = settings.quiet_hours_start
      quiet_to = settings.quiet_hours_end
      if quiet_from > quiet_to
        # The quiet hours cross midnight, such as 22 to 9.
        quiet = now.hour >= quiet_from || now.hour < quiet_to
      else
        quiet = now.hour >= quiet_from && now.hour < quiet_to
      end
      return Time.current unless quiet

      morning = now.change(hour: quiet_to)
      morning <= now ? morning + 1.day : morning
    end

    def message_for(contact)
      missing = if contact.phone_number.blank? && contact.city.blank?
        "phone_and_city"
      elsif contact.phone_number.blank?
        "phone"
      elsif contact.city.blank?
        "city"
      elsif contact.address.blank?
        "address"
      else
        "nothing"
      end

      MESSAGES.fetch(contact.language, MESSAGES["english"]).fetch(missing)
    end

    def failed_conversation
      InstagramConversation.find_by(id: arguments.first)
    end
  end
end
