account = InstagramAccount.singleton
account.save! unless account.persisted?

business_content = account.business_content || account.build_business_content
business_content.profile = {
  company_name: "Atelier Lane",
  tone: "concise, polished, friendly, fashion-savvy",
  company_description: "Atelier Lane is an ecommerce business that sources designer clothing, handbags, shoes, jewelry, and accessories from trusted retail partners and specialty buyers in the United States and the United Kingdom, then delivers curated international fashion to customers who want authentic pieces without managing overseas purchasing themselves.",
  allowed_claims: [
    "Share only details that exist in the stored business profile, FAQs, and policy entries",
    "Explain the ordering process, sourcing approach, and support flow clearly",
    "Offer a human follow-up when exact stock, price, or delivery timing needs confirmation",
    "Keep replies helpful, polished, and commercially practical"
  ],
  disallowed_claims: [
    "Do not promise availability unless it has been confirmed",
    "Do not guarantee shipping timelines beyond the written policy",
    "Do not claim discounts, customs outcomes, or brand relationships that are not stored",
    "Do not make legal, tax, or guaranteed authenticity claims beyond the documented sourcing policy"
  ],
  sourcing_model: "The business sources from reputable department stores, brand-authorized retailers, boutique partners, and established personal shoppers in the US and UK.",
  fulfillment_model: "Orders are reviewed, quoted, confirmed, secured from the source market, quality checked where possible, and then shipped to the customer with milestone updates.",
  authenticity_stance: "The business positions itself as sourcing authentic goods through reputable channels, but any final authenticity assurance should be communicated carefully and in line with the stored policy text.",
  cool_off_period_hours: 4
}

business_content.faq_entries = [
  {
    title: "About the business",
    keywords: ["about", "who are you", "business", "company", "what do you do"],
    answer: "Atelier Lane helps customers buy designer apparel, accessories, handbags, shoes, and fashion pieces sourced from the US and UK. The business focuses on authenticated retail sourcing, curated buying support, and international delivery for customers who want access to overseas fashion inventory."
  },
  {
    title: "Brands and categories",
    keywords: ["brands", "what brands", "carry", "products", "category", "designer"],
    answer: "Atelier Lane handles designer womenswear, menswear, handbags, small leather goods, shoes, jewelry, sunglasses, watches, scarves, belts, and selected seasonal accessories. Brand availability depends on current sourcing opportunities, so exact labels and pieces should be confirmed at the time of inquiry."
  },
  {
    title: "How ordering works",
    keywords: ["how to order", "buy", "purchase", "order", "process"],
    answer: "Customers usually send a product photo, link, brand name, size, color preference, and any timing requirements. The team reviews the request, confirms sourcing feasibility, shares a quote if available, and then finalizes the order once the customer approves."
  },
  {
    title: "Catalog and item requests",
    keywords: ["catalog", "collection", "what do you have", "show me", "available items"],
    answer: "The business can help with specific product searches and curated recommendations, but it should not present a fixed live catalog unless one has been confirmed. If a customer wants options, the assistant should collect the category, brand, size, and budget range for follow-up."
  },
  {
    title: "Sizing support",
    keywords: ["size", "sizing", "fit", "measurement"],
    answer: "Sizing can vary by designer and product line. The assistant can help collect the customer’s usual brand size and measurements, but final fit guidance should be framed carefully and may require human confirmation before purchase."
  },
  {
    title: "Availability checks",
    keywords: ["available", "availability", "in stock", "stock"],
    answer: "Availability changes quickly in overseas retail channels. The assistant should explain that stock must be confirmed against current sourcing options before making a final commitment."
  },
  {
    title: "Preorders and special requests",
    keywords: ["preorder", "pre-order", "special request", "rare item", "source this"],
    answer: "The business can review special sourcing requests for hard-to-find or seasonal items. These requests usually require manual checking, and the assistant should avoid promising success until the sourcing team confirms the possibility."
  },
  {
    title: "Payments",
    keywords: ["payment", "pay", "methods", "deposit"],
    answer: "Payment handling should be confirmed directly by the team during order finalization. The assistant can say that payment terms, deposits, and final settlement details are shared during the quote and confirmation stage."
  },
  {
    title: "Delivery timelines",
    keywords: ["delivery", "shipping", "how long", "timeline", "arrive"],
    answer: "Delivery timing depends on sourcing location, item confirmation, dispatch timing, customs processing, and final-mile delivery. The assistant should keep estimates general unless the policy or team has confirmed a specific timeline."
  },
  {
    title: "Gift orders",
    keywords: ["gift", "present", "gift wrap"],
    answer: "Gift orders can be discussed, but any packaging, messaging, or time-sensitive delivery promise should be confirmed manually before it is promised to the customer."
  },
  {
    title: "Customer support",
    keywords: ["support", "help", "contact", "agent", "team member"],
    answer: "If a customer needs exact order handling, brand confirmation, pricing, or exception support, the assistant should collect the request cleanly and offer a team follow-up."
  }
]

business_content.policy_entries = [
  {
    title: "Authenticity and sourcing",
    keywords: ["authentic", "original", "real", "fake", "legit", "source"],
    answer: "Atelier Lane states that it sources through reputable retail and specialty buying channels in the US and UK. The assistant should communicate the sourcing approach clearly, avoid exaggerated guarantees, and escalate any sensitive authenticity concern to a human team member."
  },
  {
    title: "Pricing and quotations",
    keywords: ["price", "pricing", "quote", "cost", "final price"],
    answer: "Quotes can vary based on source market pricing, exchange movement, shipping, and order-specific handling. The assistant should never invent a price and should explain that final quotes are confirmed after sourcing review."
  },
  {
    title: "Shipping timelines",
    keywords: ["shipping", "delivery", "time", "timeline", "how long"],
    answer: "Shipping timelines are estimates unless explicitly confirmed by the team. Transit depends on source location, procurement timing, carrier movement, customs clearance, and destination delivery conditions."
  },
  {
    title: "Customs and duties",
    keywords: ["customs", "duty", "duties", "tax", "import charges"],
    answer: "Customs, duties, and import handling can vary by shipment and destination. The assistant should not guarantee zero duties or a fixed customs outcome unless a verified policy has been communicated for that exact case."
  },
  {
    title: "Returns and exchanges",
    keywords: ["return", "exchange", "refund", "send back"],
    answer: "Return and exchange requests depend on the item condition, sourcing channel, and order status. The assistant should avoid making blanket refund promises and should explain that the team will confirm the applicable return or exchange path."
  },
  {
    title: "Cancellations",
    keywords: ["cancel", "cancellation", "change my mind"],
    answer: "Cancellation handling depends on whether sourcing or procurement has already started. The assistant should say that the team must review the order stage before confirming whether cancellation is possible."
  },
  {
    title: "Damaged or incorrect items",
    keywords: ["damaged", "wrong item", "issue", "problem", "defect"],
    answer: "If a customer reports a damaged, defective, or incorrect item, the assistant should ask them to share order details and supporting photos, then state that the team will review the case and advise the next step."
  },
  {
    title: "Support response times",
    keywords: ["response time", "when will you reply", "support hours", "how soon"],
    answer: "The assistant should avoid hard promises about response times unless the team has published them. A safe answer is that the team reviews inquiries as quickly as possible and follows up for order-specific matters."
  },
  {
    title: "Unavailable inventory",
    keywords: ["sold out", "not available", "can't find", "unavailable"],
    answer: "If an item is unavailable, the assistant should say the team can suggest alternatives or monitor similar sourcing options, but it should not imply that the exact item can definitely be secured later."
  },
  {
    title: "Sensitive claim boundaries",
    keywords: ["guarantee", "promise", "legal", "tax advice", "investment"],
    answer: "The assistant must not make legal, tax, customs, or other sensitive promises beyond the documented policies. When the question moves into a sensitive area, it should stay general and offer human clarification."
  }
]

business_content.save!
