module Dms
  # The order as the customer is shown it before it is confirmed: every item with its size and quantity, and where it goes.
  # They answer yes, or change it in their own words, and then see it again. No prices: the team confirms those.
  # The clearest answers are read in code, so this step never hangs on the AI's guess.
  class OrderCheck
    # On the bot's messages that ask whether the order is right (InstagramMessage#llm_metadata).
    MARK = "order_check".freeze
    # Instagram takes 1,000 bytes a message, and an Urdu letter is two.
    MAX_BYTES = 950

    TEXTS = {
      "english" => {
        intro: "Here is your order:", variant: "Size/colour", quantity: "Quantity", address: "Deliver to", phone: "WhatsApp",
        more: "+ %{count} more", links: "Please also send the UK link for %{items}, if you have it.", price: "Our team will confirm the price and delivery.", question: "Is everything correct?",
        again: "Is everything in your order correct?", change: "No problem! What would you like to change?",
        link: "Item from %{host}", post: "Item from our post"
      },
      "roman_urdu" => {
        intro: "Aap ka order yeh hai:", variant: "Size/colour", quantity: "Quantity", address: "Delivery address", phone: "WhatsApp",
        more: "+ %{count} aur", links: "%{items} ka UK link bhi bhej dein, agar aap ke paas hai.", price: "Price aur delivery hamari team confirm karegi.", question: "Kya sab theek hai?",
        again: "Kya aap ke order mein sab theek hai?", change: "Koi baat nahi! Aap kya change karna chahte hain?",
        link: "%{host} wala item", post: "Hamari post wala item"
      },
      "urdu" => {
        intro: "آپ کا آرڈر یہ ہے:", variant: "سائز/رنگ", quantity: "تعداد", address: "ڈیلیوری کا پتہ", phone: "واٹس ایپ",
        more: "+ %{count} مزید", links: "%{items} کا UK لنک بھی بھیج دیں، اگر آپ کے پاس ہے۔", price: "قیمت اور ڈیلیوری ہماری ٹیم کنفرم کرے گی۔", question: "کیا سب ٹھیک ہے؟",
        again: "کیا آپ کے آرڈر میں سب ٹھیک ہے؟", change: "کوئی بات نہیں! آپ کیا تبدیل کرنا چاہتے ہیں؟",
        link: "%{host} والا آئٹم", post: "ہماری پوسٹ والا آئٹم"
      }
    }.freeze

    # A yes has one of these words, and otherwise only small ones: "yes but not the bag" goes to the AI.
    YES_WORDS = %w[yes yeah yea yep yup ok okay oki sure correct right perfect good great fine confirm confirmed done
      haan han haa ji jee theek thik sahi bilkul ہاں جی ٹھیک صحیح بالکل کنفرم اوکے].map(&:squeeze).freeze
    SMALL_WORDS = %w[all is it its s that thats everything looks look the order my please pls thanks thank you sir g hai he sab kar
      kr krdo kardo kardein krdein do dein den shukriya bhai ہے سب کر دیں دو شکریہ].map(&:squeeze).freeze
    YES_EMOJI = /\A[\s\u{1F44D}\u{1F44C}\u{2705}\u{2714}\u{1F3FB}-\u{1F3FF}\u{FE0F}]+\z/
    NO = /\A\W*(?:no|nope|nah|nahi|nahin|nai|nhi|ji nahi|not correct|not right|wrong|incorrect|galat(?: hai)?|ghalat(?: hai)?|نہیں|جی نہیں|غلط(?: ہے)?)\W*\z/i
    REMOVE = /(?:remove|delete|cancel|hata|nikal|hatao|nikalo|nikaal)/i
    REMOVE_NUMBER = /\A\W*(?:please\s+)?(?:#{REMOVE.source}\s+(?:the\s+)?(?:item\s*|number\s*|no\.?\s*|#\s*)*(\d{1,2})|(?:item\s*|number\s*|no\.?\s*|#\s*)*(\d{1,2})\s+(?:ko\s+)?#{REMOVE.source})(?:\s+(?:please|pls|kar|kr|do|dein|den|dena|kardo|krdo))*\W*\z/i

    # What the customer's words say about the order they were just shown: :yes, :no, the position of an item to remove,
    # or nil for the AI to read. ♥ and "thanks" alone are not a yes.
    def self.answer(batch)
      return if batch.shared_content.present? || batch.external_product_links.present? || batch.image_urls.present?

      text = batch.messages.filter_map(&:customer_text).join(" ").strip
      return :yes if text.match?(YES_EMOJI) || yes?(text)
      return :no if text.match?(NO)

      match = text.match(REMOVE_NUMBER)
      (match[1] || match[2]).to_i if match
    end

    def self.yes?(text)
      return false if text.match?(/[?؟\d]/)

      words = text.downcase.scan(/[\p{L}\p{M}]+/).map(&:squeeze)
      (words & YES_WORDS).any? && (words - YES_WORDS - SMALL_WORDS).empty?
    end

    def self.text(key, language)
      TEXTS.fetch(language.to_s, TEXTS["english"]).fetch(key)
    end

    # What the customer is shown an item as: never a long link or a post's ID.
    def self.item_name(item, language)
      return item.name.lines.first.squish.truncate(70) if item.name.present?
      return text(:post, language) if item.media_id.present?

      host = URI.parse(item.url.to_s).host.to_s.delete_prefix("www.")
      host.present? ? format(text(:link, language), host: host) : item.label
    rescue URI::InvalidURIError
      item.label.truncate(70)
    end

    # details: what is known and may be used, by name ("phone", "city", "address").
    def initialize(items:, details:, language:)
      @items = items
      @details = details
      @language = language
    end

    # room: the bytes left for it next to the rest of the message.
    def message(room: MAX_BYTES)
      full = build(items.each_with_index.map { |item, index| full_lines(item, index + 1) })
      return full if full.bytesize <= room

      # A long order: one line per item, then as many as fit.
      items.size.downto(1) do |count|
        lines = items.first(count).each_with_index.map { |item, index| short_line(item, index + 1) }
        lines << format(text(:more), count: items.size - count) if count < items.size
        short = build([ lines.join("\n") ])
        return short if short.bytesize <= room || count == 1
      end
    end

    private

    attr_reader :details, :items, :language

    def text(key)
      self.class.text(key, language)
    end

    def build(item_texts)
      delivery = [ line(:address, address), line(:phone, details["phone"]) ].compact.join("\n")
      [ text(:intro), *item_texts, delivery, link_request, "#{text(:price)} #{text(:question)}" ].compact_blank.join("\n\n")
    end

    # Asked with the order and not before: the item is saved either way, and they can say yes without it.
    def link_request
      numbers = items.each_index.select { |index| items[index].needs_link? }.map { |index| "#{index + 1}" }
      format(text(:links), items: items.one? ? self.class.item_name(items.first, language).truncate(40) : "item #{numbers.join(", ")}") if numbers.any?
    end

    def full_lines(item, position)
      [ "#{position}. #{self.class.item_name(item, language)}", line(:variant, item.variant&.truncate(70)), line(:quantity, item.quantity) ].compact.join("\n")
    end

    def short_line(item, position)
      name = self.class.item_name(item, language).truncate(40)
      "#{position}. #{name}#{" (#{item.variant.truncate(25)})" if item.variant.present?} × #{item.quantity}"
    end

    # The city isn't repeated when the address already names it.
    def address
      parts = details.values_at("address", "city").compact_blank
      parts.pop if parts.many? && parts.first.downcase.include?(parts.last.downcase)
      parts.join(", ").presence
    end

    def line(key, value)
      "#{text(key)}: #{value}" if value.present?
    end
  end
end
