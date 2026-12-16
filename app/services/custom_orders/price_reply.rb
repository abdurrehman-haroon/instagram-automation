module CustomOrders
  # The part of a reply that gives the prices read from the customer's links, one line per item.
  # Written in code, not by the AI, so the amounts are exactly what the website shows.
  # UK prices include 20% VAT, which the customer pays, so each price shows that breakdown.
  class PriceReply
    VAT_RATE = BigDecimal("0.20")

    TEXTS = {
      "english" => {
        intro: "Here are the prices on the website:",
        item: "%{name}: £%{amount} (£%{net} + £%{vat} UK VAT)",
        estimate: ", about Rs %{pkr} in Pakistan",
        unread: "I couldn't read the price on the %{host} link. Please send a screenshot that shows the price.",
        not_uk: "The %{host} link shows the price in %{currency}. We only order from UK websites, so please send the UK link for this item.",
        team_quote: "Our team will send you the final price in rupees, with shipping to Pakistan.",
        team_confirm: "Our team will confirm the final price."
      },
      "roman_urdu" => {
        intro: "Website par prices yeh hain:",
        item: "%{name}: £%{amount} (£%{net} + £%{vat} UK VAT)",
        estimate: ", Pakistan mein taqreeban Rs %{pkr}",
        unread: "%{host} wale link se price nahi parh saka. Please price wala screenshot bhej dein.",
        not_uk: "%{host} wala link price %{currency} mein dikha raha hai. Hum sirf UK websites se order karte hain, please is item ka UK link bhej dein.",
        team_quote: "Hamari team aap ko rupees mein final price shipping ke saath bhej degi.",
        team_confirm: "Hamari team final price confirm karegi."
      },
      "urdu" => {
        intro: "ویب سائٹ پر قیمتیں یہ ہیں:",
        item: "%{name}: £%{amount} (£%{net} + £%{vat} UK VAT)",
        estimate: "، پاکستان میں تقریباً Rs %{pkr}",
        unread: "%{host} والے لنک سے قیمت نہیں پڑھی جا سکی۔ براہ کرم قیمت والا اسکرین شاٹ بھیج دیں۔",
        not_uk: "%{host} والا لنک قیمت %{currency} میں دکھا رہا ہے۔ ہم صرف UK ویب سائٹس سے آرڈر کرتے ہیں، براہ کرم اس آئٹم کا UK لنک بھیج دیں۔",
        team_quote: "ہماری ٹیم آپ کو روپے میں حتمی قیمت شپنگ کے ساتھ بھیج دے گی۔",
        team_confirm: "ہماری ٹیم حتمی قیمت کی تصدیق کرے گی۔"
      }
    }.freeze

    # The links this reply speaks about: every price read, and unread links from known UK websites.
    # An unread link from any other site is left to the AI, which knows the UK-only rule.
    def self.covered(prices)
      Array(prices).select { |price| price["found"] || Workflow::LinkQualityEvaluator.uk_shop?(price["link"]) }
    end

    def initialize(prices:, language:)
      @prices = self.class.covered(prices)
      @texts = TEXTS.fetch(language.to_s, TEXTS["english"])
    end

    # nil when there is nothing to say about the customer's links.
    def call
      return if prices.empty?

      priced = prices.select { |price| uk_price?(price) }
      lines = []
      lines << texts[:intro] if priced.any?
      lines.concat(priced.map { |price| "• #{item_line(price)}" })
      prices.reject { |price| uk_price?(price) }.each do |price|
        if price["found"]
          lines << format(texts[:not_uk], host: host(price), currency: price["currency"] || "another currency")
        else
          lines << format(texts[:unread], host: host(price))
        end
      end
      if priced.any?
        # With a rupee estimate the team only confirms it; without one, the team sends the rupee price.
        estimated = priced.any? { |price| Quote.estimate_pkr(BigDecimal(price["amount"])) }
        lines << (estimated ? texts[:team_confirm] : texts[:team_quote])
      end
      lines.join("\n")
    end

    private

    attr_reader :prices, :texts

    def uk_price?(price)
      price["found"] && price["currency"] == "GBP"
    end

    def item_line(price)
      amount = BigDecimal(price["amount"])
      vat = (amount * VAT_RATE / (1 + VAT_RATE)).round(2)
      name = price["name"] || host(price).presence || "This item"
      line = format(texts[:item], name: name, amount: money(amount), net: money(amount - vat), vat: money(vat))
      pkr = Quote.estimate_pkr(amount)
      line += format(texts[:estimate], pkr: ActiveSupport::NumberHelper.number_to_delimited(pkr.round)) if pkr
      line
    end

    def money(amount)
      ActiveSupport::NumberHelper.number_to_delimited(format("%.2f", amount))
    end

    def host(price)
      URI.parse(price["link"].to_s).host.to_s.delete_prefix("www.")
    rescue URI::InvalidURIError
      "that"
    end
  end
end
