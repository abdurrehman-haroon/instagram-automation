# No login is created here. The first visit to the app asks for the admin email and password.
account = InstagramAccount.singleton
account.save!(validate: false) unless account.persisted?

business_content = account.business_content || account.build_business_content

# Everything here goes into every AI prompt, so it is short facts only. How the bot behaves is in its prompt.
business_content.profile = {
  company_name: "Faradini",
  tone: "warm, concise, practical, low-pressure",
  company_description: "Faradini brings authentic UK fashion, beauty and lifestyle products to customers across Pakistan: in-stock items shown on Instagram, and custom orders from UK websites.",
  sourcing_model: "Custom orders are bought from official UK retailers and brand websites.",
  fulfillment_model: "The bot answers questions and collects the item, WhatsApp number and city. The team confirms price, availability, payment and delivery.",
  authenticity_stance: "Items are bought from official UK retailers and brand websites. Customer reviews are in the Reviews highlight.",
  cool_off_period_hours: 4
}

business_content.faq_entries = [
  {
    title: "How to order",
    keywords: [ "how to order", "order", "buy", "price", "pp" ],
    answer: "There are two ways to order. In-stock: items in our Instagram posts and highlights, which show the price and size. Custom order: send the product link from any UK website, such as Amazon UK, Boots or John Lewis, and the team sends a price in PKR."
  },
  {
    title: "UK links only",
    keywords: [ "usa", "china", "non uk", "other website", "link not opening" ],
    answer: "We only take UK website links: UK shipping and customs make it cheaper and faster than US, EU or Asian sites. If a link does not open, a screenshot of the item with its price in GBP works too. The team can also look for the UK link of an item."
  },
  {
    title: "Can't find the item on a UK website",
    keywords: [ "can't find", "cannot find", "no link", "amazon", "postcode", "postal code", "nahi mil raha", "link nahi" ],
    # The real postcode is only in .env.production, because this repository is public.
    answer: "If you can't find the item or its link on other UK websites, look for it on Amazon UK: https://www.amazon.co.uk - when it asks for a delivery location, enter this postcode (postal code): #{ENV.fetch("AMAZON_UK_POSTCODE", "SW1A 1AA")}, then send us the product link. If it isn't on Amazon UK either, send a screenshot or the full name of the item and the team will look for it."
  },
  {
    title: "How prices are quoted",
    keywords: [ "quote", "pricing", "price breakdown", "customs", "duty", "why so expensive" ],
    answer: "Quotes are based on the UK Faradini pricing index. Prices include the item price, weight, air shipping charges, customs duty, and the product's original and extra international packaging costs. Delivery charges to your local station are added separately."
  },
  {
    title: "Delivery time",
    keywords: [ "delivery", "shipping", "how long", "days", "weeks", "kab tak" ],
    answer: "Custom UK orders take 2 to 4 weeks. Customs in Pakistan is the slowest step and can add delays. In-stock items take 5 to 10 business days, depending on the city."
  },
  {
    title: "Delivery charges",
    keywords: [ "delivery charges", "shipping charges", "dc", "lahore" ],
    answer: "Delivery charges are Rs 350 for Lahore and Rs 500 for all other cities. These can increase if the order has multiple or heavy items. We make no profit on delivery charges; they cover packing so the goods arrive safely."
  },
  {
    title: "Confirming an order",
    keywords: [ "confirm", "order", "book" ],
    answer: "To confirm an order the team needs the full delivery address, a contact number and the advance payment."
  },
  {
    title: "Advance payment",
    keywords: [ "advance", "payment", "pay", "how much" ],
    answer: "Every order, small or large, needs an advance before the team places it: 50% on orders under Rs 10,000, 60% from Rs 10,000 to 30,000, and 75% above Rs 30,000."
  },
  {
    title: "Cash on delivery",
    keywords: [ "cod", "cash on delivery", "cash", "pay on delivery" ],
    answer: "Cash on delivery is never for the whole order: the advance is always paid first. After it, the rest can be paid cash on delivery only on orders under Rs 10,000. On larger orders the rest is also paid into our Bank of Punjab account, because couriers charge extra on high order values."
  },
  {
    title: "JazzCash, Easypaisa and bank transfer",
    keywords: [ "jazzcash", "easypaisa", "bank", "transfer", "account", "sadapay", "nayapay" ],
    answer: "Every payment goes only into our official Bank of Punjab account. You can pay by bank transfer, or send the money to that account from JazzCash, Easypaisa or another app."
  },
  {
    title: "How custom orders are shipped",
    keywords: [ "shipment", "process", "customs", "next shipment", "cut off" ],
    answer: "We buy the item on the official website. It is delivered to our UK office, flown to Pakistan, cleared through customs and dispatched from our Pakistan office. Orders ship in batches, and the team announces cut-off dates before each shipment."
  },
  {
    title: "Urgent orders",
    keywords: [ "urgent", "before", "by date", "jaldi", "fast" ],
    answer: "For an urgent date the team can sometimes use a personal traveller, which needs to be confirmed early. The team will confirm if it is possible."
  },
  {
    title: "Returns and exchanges",
    keywords: [ "return", "exchange", "refund", "wrong size", "replace" ],
    answer: "Custom orders cannot be returned or exchanged. In-stock items can be exchanged within 72 hours of receiving the item only."
  },
  {
    title: "Damaged or wrong item",
    keywords: [ "damaged", "broken", "leak", "wrong item", "wrong size", "size issue" ],
    answer: "A damaged item, such as a leaking bottle, must be reported here on Instagram within 24 hours of receiving it. If we deliver a different size or item from the one confirmed in writing, we are responsible. A size issue with a custom order is not, because custom orders cannot be refunded or exchanged."
  },
  {
    title: "Price change or out of stock",
    keywords: [ "out of stock", "price increased", "price went up", "not available" ],
    answer: "If a custom order item goes out of stock or its UK price goes up after you pay, you can pay the difference or take a refund."
  },
  {
    title: "Order tracking",
    keywords: [ "track", "tracking", "where is my order", "courier", "kab tak aayega" ],
    answer: "The courier company contacts you about delivery. We share proof of postage and tracking when we have them, but some remote areas have no tracking. For anything about your order, message us here on Instagram, our only contact channel."
  },
  {
    title: "Authenticity",
    keywords: [ "original", "authentic", "fake", "real", "legit", "trust" ],
    answer: "Everything is bought from official UK retailers and brand websites, so items are authentic. We have delivered over 1,500 orders across Pakistan; customer reviews are in our Reviews highlight."
  },
  {
    title: "Shop and pop-ups",
    keywords: [ "shop", "store", "visit", "address", "showroom", "location" ],
    answer: "Our shop is at 20-C, Phase 8 DHA Commercial Market (Broadway), Lahore. Pop-up events are announced on our Instagram."
  },
  {
    title: "Why we ask for a WhatsApp number",
    keywords: [ "why number", "whatsapp", "contact", "call" ],
    answer: "Orders are handled here on Instagram, our only contact channel. The team uses your WhatsApp number to confirm the order, and the courier uses it to arrange delivery."
  }
]

# The bot's rules live in its prompt, so no policy entries are needed.
business_content.policy_entries = []

business_content.save!
