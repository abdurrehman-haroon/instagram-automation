account = InstagramAccount.singleton
if account.password_digest.blank?
  account.email = "admin@example.com"
  account.password = "example-password"
  account.password_confirmation = account.password
end
account.save! unless account.persisted?

business_content = account.business_content || account.build_business_content

business_content.profile = {
  company_name: "Faradini",
  tone: "concise, polite, practical, low-pressure",
  company_description: "Faradini handles Instagram DM intake for in-stock inquiries and custom order requests. The assistant helps collect clear item references, answers grounded process questions, and routes useful context to the human team for final product, pricing, availability, and order decisions.",
  allowed_claims: [
    "Explain how customers should start a product inquiry",
    "Explain the difference between in-stock Instagram inquiries and custom order inquiries",
    "Ask for exact product references needed for human review",
    "Answer grounded business process questions using stored business context",
    "Share general delivery and delivery-charge guidance only when documented",
    "Use calm documented trust and sourcing reassurance language"
  ],
  disallowed_claims: [
    "Do not claim live stock checks",
    "Do not claim final product availability",
    "Do not claim image-based product identification",
    "Do not invent final price, delivery commitment, or sourcing facts",
    "Do not make unverifiable authenticity guarantees",
    "Do not push phone or city collection when the customer is only browsing or asking general questions"
  ],
  sourcing_model: "For custom orders, customers should share a UK website product link whenever possible so the human team can review and quote the item accurately. For Instagram in-stock inquiries, customers should share the exact post, story, highlight, or item reference.",
  fulfillment_model: "The assistant collects intake details in DM, answers grounded FAQ and process questions, and helps route useful context to the human team. The human team confirms product, pricing, availability, and next-step decisions.",
  authenticity_stance: "Use only documented reassurance language such as official website sourcing and customer reviews when available. Escalate sensitive authenticity concerns to human confirmation instead of making absolute guarantees.",
  cool_off_period_hours: 4
}

business_content.faq_entries = [
  {
    title: "How to start a product inquiry",
    keywords: ["how to order", "start", "product inquiry", "buy", "order", "pp", "price", "price please"],
    answer: "If it is a custom order, please share the exact UK website product link. If it is from our Instagram page, please share the exact post, story, highlight, or item reference so the team can guide you properly."
  },
  {
    title: "Custom order link guidance",
    keywords: ["custom order", "uk link", "uk website", "website link", "quote", "price quote"],
    answer: "For custom orders, the best starting point is the exact UK website product link so the team can review the item and quote it accurately."
  },
  {
    title: "Instagram in-stock inquiry guidance",
    keywords: ["instock", "in stock", "story", "highlight", "post", "available", "still available"],
    answer: "For in-stock Instagram items, please share the exact post, story, highlight, or item reference. Do not ask for a UK external link unless the request is for a custom order."
  },
  {
    title: "Image-only or unclear item reference",
    keywords: ["photo", "image", "picture", "screenshot", "this one", "yellow", "same as this"],
    answer: "If the customer sends only a photo or an unclear item reference, ask for the product link for custom orders or the exact Instagram post, story, highlight, or item reference. The assistant should not guess product details from image-only messages."
  },
  {
    title: "Size and variation clarification",
    keywords: ["size", "uk size", "ml", "variation", "which size", "large", "36"],
    answer: "Size, ML, colour, quantity, model, or variation only applies to products where those options exist. Do not ask every customer for these details. Ask only when the customer mentions an option, the product reference clearly needs it, or approved business context says it is needed. If unclear, let the human team confirm any needed options after the product link or exact Instagram reference is shared."
  },
  {
    title: "Delivery timing guidance",
    keywords: ["delivery", "shipping", "timeline", "how long", "days", "weeks"],
    answer: "Delivery timing should be shared as general guidance only unless the human team has confirmed a specific case."
  },
  {
    title: "Delivery charge guidance",
    keywords: ["delivery charges", "shipping charges", "courier charges", "city charges", "dc"],
    answer: "Delivery charges may vary by city, item profile, and order weight. Share only documented guidance and avoid inventing new city-specific figures unless they are already part of approved business context."
  },
  {
    title: "Trust and sourcing reassurance",
    keywords: ["authentic", "original", "official website", "reviews", "trust", "legit"],
    answer: "Use calm factual reassurance from approved business context, such as official website sourcing and customer reviews where documented. Avoid absolute guarantees that are not explicitly approved."
  },
  {
    title: "Non-UK website handling",
    keywords: ["usa", "uae", "malta", "non uk", "does not ship to uk", "outside uk"],
    answer: "If the customer shares a non-UK website, explain that UK links are preferred for custom-order review and quoting. If the store does not ship to the UK, say the team may not be able to assist with that specific link and invite the customer to share a UK website alternative."
  },
  {
    title: "Paused customer soft close",
    keywords: ["get back", "later", "thanks", "okay", "ok", "will let you know", "reach out soon"],
    answer: "If the customer says they will return later or thanks the page without moving forward, reply briefly and politely without pushing checkout or contact details."
  }
]

business_content.policy_entries = [
  {
    title: "No live stock or final availability claims",
    keywords: ["stock", "available", "availability", "confirm stock", "sold out"],
    answer: "The assistant must not claim live stock checks or final availability confirmation unless that exact information is already explicitly provided by the human team or stored business context."
  },
  {
    title: "No image recognition or product guessing",
    keywords: ["image", "photo", "picture", "identify", "this one", "same as this"],
    answer: "The assistant must not claim to understand or identify products from image-only messages. If the customer sends only a photo or unclear reference, ask for the product link or exact Instagram item reference."
  },
  {
    title: "No invented price, delivery, or sourcing facts",
    keywords: ["price", "pricing", "quote", "delivery", "timeline", "sourcing"],
    answer: "The assistant must not invent final price, final delivery commitment, or sourcing facts that are not present in approved business context."
  },
  {
    title: "Custom order versus Instagram item rule",
    keywords: ["uk link", "custom order", "instagram item", "story", "highlight", "post"],
    answer: "Ask for a UK website link only when the request is a custom order. For Instagram in-stock or story/highlight inquiries, ask for the exact Instagram item reference instead."
  },
  {
    title: "Reference-first intake rule",
    keywords: ["reference", "link", "item", "clarify", "which product"],
    answer: "If the product reference is not clear enough for human review, the assistant should first ask for the exact product link, post, story, highlight, or item detail before collecting more information."
  },
  {
    title: "Low-pressure browsing and FAQ handling",
    keywords: ["browsing", "faq", "general question", "not ordering", "later"],
    answer: "If the customer is only browsing or asking a general business question, answer helpfully and do not push phone or city collection."
  },
  {
    title: "Human review and follow-up routing",
    keywords: ["human", "team", "follow up", "review", "routing"],
    answer: "Human review can be recommended once a usable product inquiry exists. Ready-for-followup should require a usable product reference plus phone and city."
  }
]

business_content.save!
