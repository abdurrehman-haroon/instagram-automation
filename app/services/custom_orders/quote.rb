module CustomOrders
  # The price in rupees for a custom order from a UK website.
  # Placeholder: the product team will give the formula (the "UK pricing index": item price, weight, air shipping,
  # customs and costs). Until then it returns nil, the bot gives only the price in pounds, and the team sends the rupee price.
  module Quote
    def self.estimate_pkr(_amount_gbp)
      nil
    end
  end
end
