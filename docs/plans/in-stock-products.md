# In-stock products plan

Status: blocked. The product owner will build the way products get into the app. Tracked in [plan.md](../plan.md), item 12.

Goal: the bot knows what we have in stock, so it can suggest items itself ("we also have this in black") and help customers pick more items per chat, instead of knowing only the items they send.

## What we know

- Feed post captions follow a template: `Brand - Item / Color: X / Size: Y / Price: Rs N`. Many posts have no caption, so not every post gives a price.
- Highlights show the in-stock items by category, with the price printed on the image. The Instagram API gives apps no highlights at all, and stories only for the 24 hours they are up.
- Nothing marks an item as sold. Most items are single pieces, and some highlights are years old.
- `Instagram::OwnPostDetails` already reads a shared post's caption when a customer sends one of our posts. It only works for the connected account's posts, so the list needs the real account (item 1).
- `customer_items` holds what each customer asked about; an item from our page has `source: our_post` and a `media_id`.

## Approach

1. A `products` table: post or story id, brand, item, category, colour, size, price in rupees, post link, image, posted date, status (`available`, `sold`, `hidden`). `customer_items` gets a `product_id`.
2. A way to fill it. The product owner will decide this mechanism. Options discussed: read new posts on a schedule and parse captions; read new stories with the photo model while they are up; team entry on a Products page.
3. A Products page where the team can see, edit, mark sold or hide items, and fix ones with no caption.
4. Each turn, the AI gets up to five matching available products, found by simple word matching on brand, item and category. It uses them when the customer asks "do you have bags?", alongside the "anything else?" ask, and when they turn an item down. It still says the team will confirm availability.

## Steps

1. Table, model and Products page with add, edit and delete.
2. The fill mechanism.
3. Matching products in the AI's prompt, plus the prompt rules for suggesting them.

## Tests

- Matching picks available products by brand, item or category, and never sold or hidden ones.
- Eval chats: "do you have bags?" names products with prices; a turned-down item gets an alternative.

## Open questions

- Source: posts only, or stories as well?
- Sold items: marked by the team, hidden automatically after an age (for example 60 days), or both?
- When to suggest: only when asked or after a turned-down item, or also when they first want an item?
