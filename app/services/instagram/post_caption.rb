module Instagram
  # Reads the products listed in one of our post captions. A post can show several products, each a name line
  # followed by its colour, size and price lines:
  #
  #   Zara knit polo sweater
  #   Color Burgundy
  #   Size S
  #   Price Rs8,500
  #
  # Only products with a price line count. Hashtags and mentions are never names.
  class PostCaption
    DETAIL_LINE = /\A(?<key>prices?|sizes?|colou?rs?)\b\s*[:\-]?\s*(?<value>.*)\z/i

    Product = Struct.new(:name, :colour, :size, :price_text, :lines, keyword_init: true) do
      # "Rs8,500" or "Rs 8,500" is 8500.
      def amount
        number = price_text.to_s[/\d[\d,]*(?:\.\d+)?/]
        number && BigDecimal(number.delete(","))
      end

      def currency
        price_text.to_s.match?(/£|gbp/i) ? "GBP" : "PKR"
      end

      def variant
        [ colour, size ].compact_blank.join(", ").presence
      end
    end

    def self.products(caption)
      new(caption).products
    end

    def initialize(caption)
      @lines = caption.to_s.lines.map(&:squish).compact_blank
    end

    def products
      blocks.filter_map { |block| product_from(block) }
    end

    private

    attr_reader :lines

    # A block is the name lines before a run of detail lines, plus that run.
    def blocks
      blocks = []
      current = { names: [], details: [] }
      lines.each do |line|
        if detail?(line)
          current[:details] << line
        else
          if current[:details].any?
            blocks << current
            current = { names: [], details: [] }
          end
          current[:names] << line unless line.start_with?("#", "@")
        end
      end
      blocks << current if current[:details].any?
      blocks
    end

    def product_from(block)
      values = block[:details].to_h { |line| [ key_for(line), line.match(DETAIL_LINE)[:value] ] }
      return unless values["price"].to_s.match?(/\d/)

      Product.new(name: block[:names].last&.truncate(80), colour: values["colour"].presence, size: values["size"].presence,
        price_text: values["price"], lines: block[:details])
    end

    def detail?(line)
      match = line.match(DETAIL_LINE)
      match.present? && match[:value].present?
    end

    def key_for(line)
      case line.match(DETAIL_LINE)[:key].downcase
      when /\Aprice/ then "price"
      when /\Asize/ then "size"
      else "colour"
      end
    end
  end
end
