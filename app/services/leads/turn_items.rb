module Leads
  # The items of the chat's open lead, plus the new ones in the messages being answered.
  #
  # Links and shared posts in these messages are numbered before the AI is called, so it can say which item each
  # message is about. A shared post of ours that lists several priced items (Instagram::PostCaption) gets one number
  # per item, so the customer can want one of them or all. One more number is kept for an item the AI finds in a photo or a description, and the items
  # from earlier visits come after it, so the customer can order one again. After the AI has answered, record!
  # saves the new items and what the customer wants or declined.
  class TurnItems
    Pending = Struct.new(:number, :source, :order_type, :name, :url, :media_id, :price, :currency, :variant, :quantity, :description, :message,
      keyword_init: true)

    # Our own posts and stories are in stock; "reply" is only the message being replied to.
    SHARED_TYPES = %w[post story ad].freeze
    ORDER_TYPE_TEXT = { "custom" => "custom order from a UK website", "in_stock" => "in stock (our post)", "unknown" => "order type unknown" }.freeze
    EARLIER_ITEMS = 8
    # "The same one", "like last time": a past item asked for again without its name.
    AGAIN = /\b(?:again|same|last time|before|previous|pehle|pichl\w*|dobara|wahi|wohi)\b|دوبارہ|وہی|پہلے/i
    # Words in a label or link that never name an item.
    NOT_A_NAME = %w[www com http https html the and for with our post item].freeze

    # Words in a shop's address that say nothing about the item.
    PAGE_WORDS = %w[item items product products shop store html prod].freeze

    attr_reader :lead

    def initialize(conversation:, batch:, link_prices: [])
      @conversation = conversation
      @batch = batch
      @link_prices = link_prices
      @lead = conversation.open_lead
    end

    def existing
      @existing ||= lead ? lead.customer_items.to_a : []
    end

    def pending
      return @pending if @pending

      last_number = existing.map(&:number).max || 0
      @pending = pending_links + pending_posts
      next_number = last_number
      @pending.each do |item|
        next_number += 1
        item.number = next_number
      end
      @pending
    end

    # For an item read from a photo or described in words.
    def spare_number
      numbers = existing.map(&:number) + pending.map(&:number)
      (numbers.max || 0) + 1
    end

    def any?
      existing.any? || pending.any?
    end

    # What the AI sees about the items, one line each.
    def prompt_lines
      lines = existing.map { |item| line(item.number, item.label, item.price_text, item.order_type, [ item.variant, ("quantity #{item.quantity}" if item.quantity > 1) ].compact_blank.join(", "), item.status) }
      pending.each do |item|
        label = item.name || item.url || "our post"
        lines << line(item.number, label, money(item.price, item.currency), item.order_type, item.variant, "new in these messages")
      end
      lines << "#{spare_number}. (for an item in a photo or described in these messages, if there is one)"
      lines
    end

    def earlier_lines
      earlier.map do |number, item|
        "#{number}. #{item.label}#{" #{item.price_text}" if item.price}: #{item.status}, #{item.created_at.to_date.to_fs(:long)}"
      end
    end

    # Items from past visits, numbered after the spare number.
    def earlier
      @earlier ||= begin
        items = contact.customer_items.where.not(lead_id: lead&.id).or(contact.customer_items.where(lead_id: nil))
        items.newest_first.limit(EARLIER_ITEMS).each_with_index.to_h { |item, index| [ spare_number + 1 + index, item ] }
      end
    end

    # The newest item, when it is a link whose page gave no price: the bot then asks for a screenshot, and this photo is it.
    # Not when the link's address names a different product.
    def link_awaiting_screenshot(facts)
      # Kept, because record! fills the item in.
      return @link_awaiting_screenshot if defined?(@link_awaiting_screenshot)

      item = existing.max_by(&:number)
      waiting = item && item.source == "link" && item.price.nil? && item.name.blank? && pending.empty?
      words = waiting ? page_words(item.url).to_s.scan(/[[:alpha:]]{4,}/) - PAGE_WORDS : []
      other_product = words.any? && facts["photo_item"].present? && shared_words(words.join(" "), facts["photo_item"]).empty?
      @link_awaiting_screenshot = (item if waiting && !other_product)
    end

    # Saves the new items and the customer's choices. Opens a lead once there is an item or a number to follow up.
    def record!(facts:, phone_given:)
      linked, link = item_given_link(facts)
      found = found_items(facts) - [ link ]
      screenshot = found.find { |item| item.source == "screenshot" }
      if screenshot && (awaiting = link_awaiting_screenshot(facts))
        price = decimal(screenshot.price)
        awaiting.update!({ name: screenshot.name, price: price, currency: (screenshot.currency if price), description: screenshot.description }.compact)
        found -= [ screenshot ]
      end
      # The model sometimes picks a past item the customer never mentioned, so their words must point to it.
      again = facts["wants_items"].to_a.filter_map { |number| earlier[number] }.select { |item| asked_again?(item) }
      return lead if found.empty? && again.empty? && existing.empty? && !phone_given

      @lead ||= conversation.open_lead!
      created = found.map { |item| create_item(item) }
      items = (existing + created).index_by(&:number)
      items[screenshot.number] = awaiting if awaiting
      if linked
        add_link!(linked, link)
        items[link.number] = linked
      end
      # An item from a past visit they want again joins this visit, under the number the AI used for it.
      again.each { |item| items[earlier.key(item)] = existing_copy(item) || copy_item(item) }

      wants = chosen(facts["wants_items"], items, described: created)
      declined = chosen(facts["declined_items"], items, described: created)
      # The model sometimes reports only one of the two items of "I want both".
      wants |= created if created.size == 2 && declined.empty? && facts["wants_to_buy"] == "yes" && both_wanted?
      # The model sometimes says it added "add this too" without reporting it.
      wants |= created if declined.empty? && add_asked? && existing.any?(&:wants?)
      # Wanting nothing at all turns down every item.
      declined = items.values if facts["refused"] == "purchase"
      # "I want this" or a phone number without saying which: the newest item, unless it shares a post with others.
      if wants.empty? && (facts["wants_to_buy"] == "yes" || phone_given) && items.values.none?(&:wants?)
        described = created.select { |item| item.source == "description" }
        wants = described.many? ? described : [ linked || newest_unless_ambiguous(created.presence || items.values) ].compact
      end
      (wants - declined).each { |item| item.update!(status: "wants") unless item.status == "ordered" }
      declined.each { |item| item.update!(status: "declined") unless item.status == "ordered" }
      save_sizes!(facts, items, created)
      save_quantities!(facts, items, created)
      lead.customer_items.reset
      lead.update!(wanted_at: Time.current) if lead.wanted_at.nil? && said_they_want_it?(facts, phone_given)
      lead
    end

    private

    attr_reader :batch, :conversation, :link_prices

    # A link on its own is treated as wanting the item, so the bot can go on, but it isn't them saying so. The home page
    # counts only those who said it.
    def said_they_want_it?(facts, phone_given)
      return false unless phone_given || facts["wants_to_buy"] == "yes" || facts["wants_items"].present?

      lead.customer_items.any?(&:wants?) && customer_words.gsub(%r{https?://\S+}, "").match?(/\S/)
    end

    # "Add this too", but not "can you add this?" or "don't add it".
    def add_asked?
      customer_words.match?(/\b(?:add|include)\b/i) && !customer_words.match?(/[?؟]|\b(?:don'?t|dont|do not|not|no|nahi|nahin|na|mat)\b/i)
    end

    def customer_words
      @customer_words ||= batch.messages.filter_map(&:customer_text).join(" ").tr("’", "'")
    end

    def both_wanted?
      customer_words.match?(/\b(?:both|dono|donon)\b|دونوں/i)
    end

    def contact
      conversation.instagram_contact
    end

    # The AI has one spare number for everything described in words, so that number means all of them.
    def chosen(numbers, items, described:)
      described = described.select { |item| item.source == "description" }
      numbers.to_a.flat_map { |number| number == spare_number && described.any? ? described : [ items[number] ] }.compact.uniq
    end

    # The item from a photo or description that the one new link in these messages is for, and that link.
    # The model sometimes misses that the link is for it, or takes another item's link for it, so the names are compared.
    def item_given_link(facts)
      links = pending.select { |item| item.source == "link" }
      return unless links.one?

      link = links.first
      without_link = existing.select { |item| item.url.blank? && item.media_id.blank? && item.status != "ordered" }
      item = without_link.reverse.find { |own| same_product?(own.name, link.name || page_words(link.url)) }
      item ||= without_link.find { |own| own.number == facts["link_for_item"] && (link.name.blank? || shared_words(own.name, link.name).any?) }
      [ item, link ] if item
    end

    # Every word of the shorter name is in the longer one: "Leather Tote" and "Leather Tote Bag".
    def same_product?(name, other)
      shorter = [ name_words(name), name_words(other) ].min_by(&:size)
      shorter.many? && shared_words(name, other).size == shorter.size
    end

    def shared_words(name, other)
      name_words(name) & name_words(other)
    end

    def name_words(name)
      name.to_s.downcase.scan(/[[:alnum:]]{2,}/).uniq - NOT_A_NAME
    end

    # A page that can't be read still often names the item in its address: "/velvet-matte-foundation/p/123".
    def page_words(url)
      URI.parse(url.to_s).path
    rescue URI::InvalidURIError
      nil
    end

    def add_link!(item, link)
      price = decimal(link.price)
      item.update!({ url: link.url, order_type: "custom", name: link.name, price: price, currency: (link.currency if price) }.compact)
    end

    def save_sizes!(facts, items, created)
      facts["sizes"].to_a.each do |entry|
        # Several described items share the spare number, and already have their own sizes.
        next if entry["item"] == spare_number && created.many?

        save_size!(items[entry["item"]], entry["size"])
      end
      # An item described again, now with its size, is already saved under its name.
      facts["new_items"].to_a.each do |described|
        own = existing.find { |item| item.name.to_s.casecmp?(described["name"]) }
        save_size!(own, described["size"]) if own && described["size"]
      end
    end

    def save_quantities!(facts, items, created)
      facts["quantities"].to_a.each do |entry|
        next if entry["item"] == spare_number && created.many?

        items[entry["item"]]&.update!(quantity: entry["quantity"])
      end
      facts["new_items"].to_a.each do |described|
        own = existing.find { |item| item.name.to_s.casecmp?(described["name"]) }
        own.update!(quantity: described["quantity"]) if own && described["quantity"]
      end
    end

    # "M" alone doesn't replace "Black, M".
    def save_size!(item, size)
      return if item.nil? || item.variant.to_s.downcase.split(/,\s*/).include?(size.downcase)

      item.update!(variant: size)
    end

    def line(number, label, price, order_type, variant, status)
      details = [ price, ORDER_TYPE_TEXT[order_type], variant, status ].compact_blank.join(", ")
      "#{number}. #{label.to_s.truncate(120)} (#{details})"
    end

    def money(price, currency)
      return if price.nil?

      currency == "GBP" ? format("£%.2f", price) : "Rs #{price.to_i}"
    end

    def pending_links
      known = existing.filter_map(&:url)
      new_links = Array(batch.external_product_links).reject { |link| known.include?(link) }
      new_links.map do |link|
        price = Array(link_prices).find { |found| found["link"] == link && found["found"] } || {}
        message = message_with { |candidate| Array(candidate.payload["external_product_links"]).include?(link) }
        Pending.new(source: "link", order_type: "custom", url: link, name: price["name"],
          price: price["amount"], currency: price["currency"], message: message)
      end
    end

    def pending_posts
      known = existing.filter_map(&:media_id)
      Array(batch.shared_content).flat_map do |shared|
        shared = shared.to_h.stringify_keys
        media_id = shared["media_id"].presence
        next [] if media_id.nil? || known.include?(media_id) || SHARED_TYPES.exclude?(shared["content_type"].to_s)

        known << media_id
        message = message_with do |candidate|
          Array(candidate.payload["shared_content"]).any? { |content| content.is_a?(Hash) && content["media_id"] == media_id }
        end
        post_items(shared, media_id, message)
      end
    end

    # The title Instagram sends is the post's caption: one item per priced product in it, or the whole post as one.
    def post_items(shared, media_id, message)
      products = Instagram::PostCaption.products(shared["title"])
      if products.empty?
        return [ Pending.new(source: "our_post", order_type: "in_stock", media_id: media_id, name: shared["title"].presence, message: message) ]
      end

      products.map do |product|
        Pending.new(source: "our_post", order_type: "in_stock", media_id: media_id, name: product.name || shared["title"].presence,
          price: product.amount, currency: product.currency, variant: product.variant, message: message)
      end
    end

    # The pending ones, then one read from a photo or described, unless the lead already has it by name.
    def found_items(facts)
      items = pending.dup
      names = (existing.filter_map(&:name) + items.filter_map(&:name)).map(&:downcase)
      if facts["photo_item"].present? && names.exclude?(facts["photo_item"].downcase)
        currency = facts["photo_currency"].presence_in(CustomerItem::CURRENCIES)
        items << Pending.new(number: spare_number, source: "screenshot", order_type: "custom", name: facts["photo_item"],
          price: (facts["photo_price"] if currency), currency: currency, description: facts["image_description"],
          message: message_with { |candidate| candidate.image_urls.any? })
      elsif pending.empty?
        described = facts["new_items"].to_a.uniq { |item| item["name"].downcase }.reject { |item| names.include?(item["name"].downcase) }
        described.each_with_index do |item, index|
          items << Pending.new(number: spare_number + index, source: "description", order_type: "unknown", name: item["name"],
            variant: item["size"], quantity: item["quantity"], message: batch.latest_message)
        end
      end
      items
    end

    # One post with several items doesn't say which one "this" is, so the AI has to ask.
    def newest_unless_ambiguous(candidates)
      newest = candidates.max_by(&:number)
      return newest if newest.nil? || newest.media_id.blank?

      newest unless candidates.count { |item| item.media_id == newest.media_id } > 1
    end

    def create_item(item)
      lead.customer_items.create!(
        instagram_contact: contact, instagram_conversation: conversation, first_message: item.message || batch.latest_message,
        number: item.number, source: item.source, order_type: item.order_type, name: item.name, url: item.url,
        media_id: item.media_id, price: decimal(item.price), currency: item.currency, variant: item.variant,
        description: item.description, quantity: item.quantity || 1
      )
    end

    def asked_again?(item)
      # A new link from the same shop shares words with an old one, so links don't count.
      text = Array(batch.messages).filter_map(&:customer_text).join(" ").gsub(%r{https?://\S+}, " ")
      words = item.label.to_s.downcase.scan(/[[:alnum:]]{3,}/) - NOT_A_NAME
      text.match?(AGAIN) || words.any? { |word| text.downcase.match?(/\b#{Regexp.escape(word)}\b/) }
    end

    def existing_copy(item)
      existing.find do |own|
        (item.url.present? && own.url == item.url) ||
          (item.media_id.present? && own.media_id == item.media_id && own.name.to_s.casecmp?(item.name.to_s)) ||
          (item.url.blank? && item.media_id.blank? && item.name.present? && own.name.to_s.casecmp?(item.name))
      end
    end

    def copy_item(item)
      lead.customer_items.create!(
        item.slice(:source, :order_type, :name, :url, :media_id, :price, :currency, :description, :variant).merge(
          instagram_contact: contact, instagram_conversation: conversation, first_message: batch.latest_message,
          number: lead.next_item_number
        )
      )
    end

    def decimal(value)
      number = value.to_s[/\d[\d,]*(?:\.\d+)?/]
      return if number.nil?

      BigDecimal(number.delete(","))
    rescue ArgumentError
      nil
    end

    def message_with(&block)
      Array(batch.messages).find(&block)
    end
  end
end
