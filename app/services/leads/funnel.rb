module Leads
  # How far customers got in the last days, one count per step. A customer counts once, at the furthest they came, so
  # each step also has everyone from the steps after it.
  class Funnel
    PERIODS = [ 7, 30, 90 ].freeze
    STEPS = {
      messaged: "Messaged you", asked: "Asked about an item", wanted: "Wanted to buy", number: "Gave their number",
      shown: "Saw their order", confirmed: "Confirmed the order"
    }.freeze

    Step = Struct.new(:label, :count, :lost, :percent, keyword_init: true)

    attr_reader :days

    def initialize(days: nil)
      @days = PERIODS.include?(days.to_i) ? days.to_i : 30
    end

    def steps
      @steps ||= begin
        reached = []
        # From the last step back: someone who confirmed also counts as having given a number, even if they refused it.
        counts = STEPS.keys.reverse.to_h { |step| [ step, (reached |= customers_at(step)).size ] }
        previous = nil
        STEPS.map do |step, label|
          count = counts.fetch(step)
          row = Step.new(label: label, count: count, lost: previous.to_i - count, percent: percent(count, counts.fetch(:messaged)))
          row.lost = 0 if previous.nil?
          previous = count
          row
        end
      end
    end

    def any?
      steps.first.count.positive?
    end

    # The step where most customers stopped, or nil when nobody did.
    def biggest_drop
      steps.max_by(&:lost).then { |step| step if step.lost.positive? }
    end

    def step_before(step)
      steps[steps.index(step) - 1]
    end

    private

    def since
      @since ||= days.days.ago
    end

    def percent(count, total)
      total.zero? ? 0 : (count * 100.0 / total).round
    end

    # The chats, one per customer, that got to this step.
    def customers_at(step)
      leads = Lead.where(created_at: since..)
      scope = case step
      when :messaged then InstagramMessage.inbound_scope.customer_scope.since(since)
      when :asked then leads.joins(:customer_items)
      when :wanted then leads.where(stage: %w[interested contactable ready]).joins(:customer_items)
      when :number then leads.where(stage: %w[contactable ready])
      when :shown then leads.where.not(order_shown_at: nil).or(leads.where(stage: "ready"))
      when :confirmed then leads.where.not(order_confirmed_at: nil)
      end
      scope.distinct.pluck(:instagram_conversation_id)
    end
  end
end
