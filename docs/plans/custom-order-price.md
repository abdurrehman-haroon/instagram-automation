# Custom order price plan

Status: parts 1 to 3 done (pounds from links and screenshots). Part 4, the rupee estimate, is blocked on the formula. Tracked in [plan.md](../plan.md), items 2 and 6.

Goal: when a customer sends a UK product link or a screenshot of one, the bot reads the item's price in pounds, tells the team, and later gives the customer an estimate in rupees that the team confirms.

## How customers ask today

- They send a UK website link (Amazon UK, Boots, John Lewis, brand UK sites), often several at once, and want one total.
- If a link does not open, the team asks for a screenshot of the price in pounds.
- Non-UK links are refused: UK shipping and customs are cheaper and faster.
- The team quotes in rupees with a "UK pricing index" (item price, weight, air shipping, customs and costs), plus delivery to the customer's city. A UK site's delivery charge is added too. The formula is not written down yet.

## What the bot will do

1. A customer sends a link or a screenshot.
2. The bot reads the item name, the price and the currency.
3. If the price is not in pounds, the UK-only rule applies, as now.
4. Until a formula exists: the reply says the price on the site ("It is £45 on the site") and that the team will send the price in rupees. The team gets the pound price in the handoff summary.
5. With a formula: the reply gives an estimate ("about Rs 21,000, the team will confirm"), only when the setting is on.

## Part 1: price from a link

A new `CustomOrders::LinkPrice` service, called from `Dms::ProcessAiTurn` next to `Instagram::OwnPostDetails`, for up to 3 links a turn. It tries three ways, in order, and keeps the first that gives a price:

1. **Product data in the page** (`<script type="application/ld+json">`, schema.org `Product` and `Offer`: `name`, `price`, `priceCurrency`). Shopify, WooCommerce, Magento and most brand sites have it for Google. Exact.
2. **Meta tags**: `og:price:amount`, `product:price:amount` and `itemprop="price"`, with their currency tags.
3. **The AI reads the page's visible text** (trimmed to a few thousand characters) and returns name, price and currency, or nothing. The text is data: the prompt says so, and the answer is checked in code. The price must appear in the page text.

Fetching rules:

- Only `http` and `https`, at most 3 redirects, a 5-second timeout and a 2 MB limit.
- The host must resolve to a public address, never localhost or a private network, so a link can't reach our own servers.
- An honest User-Agent. A site that blocks bots or needs JavaScript (often Amazon and Zara) gives no price: the bot then asks for a screenshot, as the team does now.
- Results are cached for 6 hours per link in `Rails.cache`.
- Failures are logged with the conversation ID and the host only, never the full link.

## Part 2: price from a screenshot

The vision model already describes photos. It gets one more output field, `photo_price` (`item`, `amount`, `currency`, or null), filled only when the photo shows a product page or a price tag. Code accepts it only for pounds and only when the amount is a plain number.

The same field reads `Price: Rs N` on our own stories and highlights, which helps in-stock prices until the real account is connected.

## Part 3: where the price goes

- The conversation state keeps each item: `name`, `price_gbp`, `uk_delivery_gbp`, `source` (`page`, `meta`, `ai` or `screenshot`) and the link.
- `Handoffs::SummaryBuilder` adds a line such as "UK price: £45.00 + £4.95 UK delivery (read from the page)", and the total when there are several items.
- The dashboard's conversation view shows the same.
- `ReplyGuardrails` already allows a price whose amount is in approved text. The pound amounts read in code become approved text. Rupee amounts stay blocked until Part 4.

## Part 4: the estimate in rupees (needs the formula)

- `CustomOrders::Quote` works out the estimate from settings in DM settings, for example: rate per pound, shipping per item or per kg, customs percent, margin percent, rounding. The product team decides the formula, and the settings follow it.
- The page rarely gives the weight. If the formula needs it, either use a shipping charge per item category, or leave the estimate to the team.
- Off by default (`custom_quote_enabled`). When on, the reply says "about Rs X, the team will confirm", and the rupee amount becomes approved text for that reply only.

## Tests

- `LinkPrice`: saved sample pages (made up, under `test/fixtures/files/`) for JSON-LD, meta tags, text only and no price. No network in tests, as with `TestPostCaptions`.
- Fetching: private addresses, too many redirects, timeouts and big pages are refused.
- `ProcessAiTurn`: a UK link gives the pound price in the reply and the summary. A blocked link asks for a screenshot. A non-pound price follows the UK-only rule.
- Eval chats: a UK link with a price, two links with a total, and a screenshot.

## Order of work

1. Link price with JSON-LD and meta tags, saved in state and shown in the handoff summary. The customer reply says the price in pounds.
2. AI fallback for pages without product data.
3. Screenshot price through the vision model.
4. The rupee estimate, once the formula is known.

## Open questions

- The formula: what goes into the "UK pricing index", and does it depend on weight or item type?
- Should the bot tell customers the pound price, or only tell the team?
- UK prices include 20% VAT. Does the team pay it, or claim it back on export?
- For several links, one total or a price per item?
