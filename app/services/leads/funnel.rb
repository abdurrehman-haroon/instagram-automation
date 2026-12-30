module Leads
  # How far customers got in the last days, one count per step. A customer counts once, at the furthest they came, so
  # each step also has everyone from the steps after it.
  # Personal and test chats are left out, and so are customers who only asked about an order they placed before.
  class Funnel
    PERIODS = [ 7, 30, 90 ].freeze
    STEPS = {
      messaged: "Messaged you", asked: "Asked about an item", wanted: "Wanted to buy", number: "Gave their number",
      shown: "Saw their order", confirmed: "Confirmed the order"
    }.freeze
    # Instagram lets us answer for 24 hours after the customer's last message.
    QUIET_AFTER = 24.hours

    # stopped: how many came this far and no further. quiet: how many of those haven't written for a day.
    # quiet_for: seconds since the last message of the ones who stopped, the middle one.
    Step = Struct.new(:key, :label, :count, :stopped, :percent, :quiet, :quiet_for, keyword_init: true)

    attr_reader :days

    def initialize(days: nil)
      @days = PERIODS.include?(days.to_i) ? days.to_i : 30
    end

    def steps
      @steps ||= STEPS.each_with_index.map do |(key, label), index|
        following = STEPS.keys[index + 1]
        silences = following ? (reached[key] - reached[following]).map { |id| silence(id) }.sort : []
        Step.new(key: key, label: label, count: reached[key].size, stopped: silences.size, percent: percent(reached[key].size),
          quiet: silences.count { |seconds| seconds > QUIET_AFTER }, quiet_for: silences[silences.size / 2])
      end
    end

    def any?
      steps.first.count.positive?
    end

    # The step where most customers stopped, or nil when nobody did.
    def biggest_drop
      steps.max_by(&:stopped).then { |step| step if step.stopped.positive? }
    end

    # Everyone who hasn't confirmed an order and hasn't written for a day.
    def gone_quiet
      steps.sum(&:quiet)
    end

    # Customers who only wrote about an order they placed before, so they aren't on their way to a new one. Those who also
    # asked about an item in this period are counted in the steps instead.
    def existing_customers
      existing.size
    end

    def percent(count)
      total = reached[:messaged].size
      total.zero? ? 0 : (count * 100.0 / total).round
    end

    private

    def since
      @since ||= days.days.ago
    end

    # The chats at each step. From the last step back: someone who confirmed also counts as having given a number, even
    # if they refused it.
    def reached
      @reached ||= begin
        chats = []
        STEPS.keys.reverse.to_h { |step| [ step, chats |= customers_at(step) ] }
      end
    end

    def silence(conversation_id)
      @last_messages ||= InstagramMessage.inbound_scope.customer_scope.where(instagram_conversation_id: reached[:messaged])
        .group(:instagram_conversation_id).maximum(Arel.sql("COALESCE(received_at, sent_at, instagram_messages.created_at)"))
      last = @last_messages[conversation_id]
      last ? [ Time.current - last, 0 ].max : 0
    end

    # The chats, one per customer, that got to this step.
    def customers_at(step)
      scope = case step
      when :messaged then return messaged - existing
      when :asked then leads.joins(:customer_items)
      when :wanted then leads.where.not(wanted_at: nil)
      # The number may have been saved later, by the team or after the lead was closed.
      when :number then leads.where(stage: %w[contactable ready]).or(leads.where.not(wanted_at: nil).where(instagram_contact_id: with_number))
      when :shown then leads.where.not(order_shown_at: nil).or(leads.where(stage: "ready"))
      # They said yes to the bot, or agreed it with the team, who marked the item ordered.
      when :confirmed then leads.where.not(order_confirmed_at: nil).or(leads.where(id: CustomerItem.where(status: "ordered").select(:lead_id)))
      end
      scope.distinct.pluck(:instagram_conversation_id)
    end

    def leads
      Lead.from_shoppers.where(created_at: since..)
    end

    def with_number
      InstagramContact.where.not(phone_number: [ nil, "" ]).select(:id)
    end

    def messaged
      @messaged ||= InstagramMessage.from_shoppers.inbound_scope.customer_scope.since(since).distinct.pluck(:instagram_conversation_id)
    end

    def existing
      @existing ||= InstagramConversation.where(id: messaged, asked_about_order_at: since..).where.not(id: leads.select(:instagram_conversation_id)).ids
    end
  end
end
