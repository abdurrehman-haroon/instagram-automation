# Plan

Every piece of work we have agreed to do, with its status and how it ended. This file replaces the separate plan and design docs.

## How to use this file

- When we decide to do something ("we will do this"), add it under **Open** with a goal and the next steps.
- When work starts, move it to **In progress**. When it is finished, move it to **Done** and write a **Resolution**: what was built, the main files and the date.
- If we drop an idea, move it to **Dropped** and say why.
- Keep each entry short. When a piece of work needs real design (data model, steps, open questions), write it in `docs/plans/<name>.md` and link it from the entry. See [plans/README.md](plans/README.md).
- Explain how a finished feature works in `README.md`, not here.
- Use dates like 2026-12-16. Never add customer data or secrets (see `CLAUDE.md`).

Status: `open`, `in progress`, `blocked` (waiting on someone), `done` or `dropped`.

| # | Item | Status |
|---|---|---|
| 1 | [Connect the real Instagram account](#1-connect-the-real-instagram-account) | in progress |
| 2 | [Custom order price in rupees](#2-custom-order-price-in-rupees) | blocked |
| 3 | [Business content answers](#3-business-content-answers) | blocked |
| 4 | [Measure the DM funnel](#4-measure-the-dm-funnel) | open |
| 5 | [Multi-tenant: several accounts](#5-multi-tenant-several-accounts) | open |
| 21 | [Made-up products, promised pictures, off-topic and angry chats](#21-made-up-products-promised-pictures-off-topic-and-angry-chats) | done |
| 22 | [Smaller findings from the local chat review](#22-smaller-findings-from-the-local-chat-review) | open |
| 23 | [Fixes from the production chat review](#23-fixes-from-the-production-chat-review) | in progress |
| 20 | [Live DM retest of items 16 and 17](#20-live-dm-retest-of-items-16-and-17) | blocked |
| 12 | [In-stock products](#12-in-stock-products) | blocked |
| 13 | [Admin and business pages](#13-admin-and-business-pages) | done |
| 14 | [New look for the pages](#14-new-look-for-the-pages) | done |
| 15 | [Button fixes from the live DM test](#15-button-fixes-from-the-live-dm-test) | done |
| 16 | [Confirm saved details, and button follow-ups](#16-confirm-saved-details-and-button-follow-ups) | done |
| 19 | [Customers merged into Chats, Leads as an order list](#19-customers-merged-into-chats-leads-as-an-order-list) | done |
| 18 | [Cleaner dashboards](#18-cleaner-dashboards) | done |
| 17 | [Made-up answers from the live DM test](#17-made-up-answers-from-the-live-dm-test) | done |
| 6 | [Custom order price in pounds](#6-custom-order-price-in-pounds) | done |
| 7 | [Smarter, cheaper DM flow](#7-smarter-cheaper-dm-flow) | done |
| 8 | [Cleanup pass](#8-cleanup-pass) | done |
| 9 | [Chat state in typed columns](#9-chat-state-in-typed-columns) | done |
| 10 | [One way to hand over a request for a person](#10-one-way-to-hand-over-a-request-for-a-person) | done |
| 11 | [Readability pass](#11-readability-pass) | done |

---

## In progress

### 1. Connect the real Instagram account

**Status:** in progress

**Goal:** faradini.pakistan is answered by the bot in production, while local development stays on a test account.

**Done (2026-12-20):** a separate Meta app for production with faradini.pakistan as Instagram Tester, published without App Review. The production server runs at `https://dmdealer.xyz` with its own `.env.production`, seeded with the business content and settings, and connected to faradini.pakistan. Webhooks are verified and subscribed to `messages`, `messaging_postbacks`, `message_reactions` and `comments`. Replies are sent (`INSTAGRAM_SEND_REPLIES=true`), as the owner decided.

**Next steps:**

1. Check that a real DM and a real comment arrive and get the right reply. Comments may need Advanced Access.
2. Check that `Instagram::OwnPostDetails` reads a real caption.
3. Stop the request log on the server from writing webhook query strings, which include the verify token.

Found in the first production test (2026-12-20): a post showing two products was saved as one item, so a customer asking for both got one. Fixed: each priced product in a post's caption is now its own item (`Instagram::PostCaption`, `Leads::TurnItems`).

Also found then: the turn that made the lead ready asked one more question, and the handoff left it unanswered. That turn now always ends with an order confirmation (`Dms::OrderConfirmedReply`).

And: the bot asked for a "complete" address right after getting a short one. Any address now counts, and the code drops a question for a detail given in the same message.


---

## Open

### 20. Live DM retest of items 16 and 17

**Status:** blocked, waiting for the Instagram account we send test DMs from to be recovered. Instagram locked it during the third live DM test (2026-12-17).

**Detailed plan:** [plans/live-dm-retest.md](plans/live-dm-retest.md).

**Goal:** check in real DMs what was so far only checked with tests and eval chats: a post with no price, a saved city in a delivery answer, a damaged item, a full order with "Yes, same", the early number fix, the price fix and the new payment answers.

**Next steps:** once the account is back, run the paths in the detailed plan and report the results.

### 2. Custom order price in rupees

**Status:** blocked, waiting on the product team for the formula.

**Detailed plan:** [plans/custom-order-price.md](plans/custom-order-price.md), Part 4.

**Goal:** after reading a UK price (item 6), give the customer an estimate in rupees ("about Rs 21,000, the team will confirm").

**Now:** `CustomOrders::Quote.estimate_pkr` returns `nil`, so the bot gives only the pound price and the team sends the rupee price.

**Next steps:**

1. Get the "UK pricing index" formula: item price, weight, air shipping, customs and costs, plus delivery to the customer's city.
2. Put its inputs in DM settings (for example rate per pound, shipping per item or per kg, customs percent, margin percent, rounding), behind a switch that is off by default.
3. When it is on, let the rupee amount through `ReplyGuardrails` for that reply only.

**Open questions:**

- Does the formula depend on weight or item type? Pages rarely give the weight.
- Should the customer see the pound price, or only the team?
- UK prices include 20% VAT. Does the team pay it or claim it back on export?
- For several links, one total or a price per item?

### 3. Business content answers

**Status:** blocked, waiting on the product team for one last answer.

**Goal:** short, correct answers in Knowledge for delivery time and charges, payment, returns, order steps and tracking. All of it goes into every AI reply, so keep it short.

**Answered and in the seed:** delivery time and charges, how prices are quoted, returns and exchanges, which UK sites (any), the advance (50%, 60% or 75% by order value), cash on delivery (under Rs 10,000 only), payment into the Bank of Punjab account only, damaged or wrong items, price changes after payment, tracking, and Instagram as the only contact channel.

**Still to ask:** whether the advance is refunded when a customer cancels.

**Next steps:** add that answer to the Knowledge page and `db/seeds/instagram_account_business_content.rb`.

### 4. Measure the DM funnel

**Status:** open

**Goal:** a dashboard view of chats, then product, phone, city and handoff, with the tokens each reply used.

**Now:** the steps are on both home pages (`Leads::Funnel`, item 23). Each AI reply records its prompt and cached tokens (`Ai::ReplyComposer`), but nothing shows them yet.

### 5. Multi-tenant: several accounts

**Status:** open, after item 1.

**Detailed plan:** [plans/multi-tenant.md](plans/multi-tenant.md)

**Goal:** one app serving several Instagram Professional accounts, each in its own organization with its own login, business content, settings, conversations and leads.

**Approach:** the `acts_as_tenant` gem, an `Organization` model and `organization_id` on every tenant table. The tenant comes from the signed-in admin, the webhook's account ID or the job's arguments. Existing rows move to a first organization, and no data is dropped.

### 23. Fixes from the production chat review

**Status:** in progress

**Goal:** fix what the production chats of 2026-12-20 to 2026-12-29 showed.

**Done and deployed (2026-12-29, commit `f6f458b`):**

- Phone numbers from any country are saved (`Workflow::Contacts::DetailExtractor`). Before, only Pakistani mobiles were, so a buyer with a foreign number never became a ready lead.
- Messages sent while the team has a chat are never answered by the bot when the pause ends, and nobody is emailed about them, as the owner decided.
- More wordings of "where is my order" are caught in code. A chat the team wrote in lately goes to the team instead of getting "What are you looking for?".

**Done and deployed (2026-12-30, commit `229382a`):**

- Both chat pages show photos, shared posts, stories, videos and reels and play voice notes, from copies the server keeps (`Instagram::SaveMediaJob`, `ChatMediaController`). The files of all earlier messages were saved after the deploy.
- Shades, sizes and colours are saved per item, and several items described in one message become separate items. Before, the AI could report only one item and one size per message, and the prompt never explained the size.
- After a picture of a product the bot asks for its UK link (`Dms::UkLinkRequest`), and that link goes on the same item. The screenshot asked for after an unreadable link also fills in that link's item.
- The eval chats use the production DM settings (`db/seeds/dm_settings.rb`) and can send pictures.
- Replies to a picture follow the customer's language: the picture model mixed up Urdu script, Roman Urdu and English.
- The customer is shown the whole order, without prices, and the order is confirmed only after their yes (`Dms::OrderCheck`). They can change or remove items in their own words. With no answer for 30 minutes the team gets the order, marked as not confirmed (`Instagram::UnconfirmedOrderJob`).
- Every bot DM is signed "– Faradini Assistant 🤖" (`Dms::Sender`), as the owner asked. Public comment replies are not.
- The quantity of each item is saved and shown in the order, the emails and the dashboards.

**Done and deployed (2026-12-30, commit `7f3fae8`):**

- A described item is always saved, and its UK link is asked for with the order (`Ai::DescribedItems`, `CustomerItem#needs_link?`).
- The bot knows which reel was shared and whether it is ours (`Instagram::SharedReels`).
- "I can't find the link" gets Amazon UK and our postcode (`Dms::CantFindLink`).
- "Where customers stop" on both home pages (`Leads::Funnel`), from item 4.

**Done and deployed (2026-12-30, commit `6ad2447`):**

- "Where customers stop" is drawn as a flow from left to right, with who stopped at each step and who has gone quiet.
- A shared reel older than our newest 500 posts is "maybe ours" instead of "another page's" (`Instagram::SharedReels`).

**Done and deployed (2026-12-30, commit `7a308a0`):**

- Personal chats: marked by the team or noticed by the bot, which then stays quiet. They aren't counted (README, Personal and test chats).

**Done and deployed (2026-12-30, commit `fb791af`):**

- A "Test" mark for the team's own chats: answered, but not counted.

**Done and deployed (2026-12-30, commit `9aaa780`):**

- The Customer box says who added the phone, city and address, the bot or the team, and a number the team adds moves the open lead to contactable (README, Details added by the team).

**Done and deployed (2026-12-30, commit `cd24c9b`):**

- "Where customers stop" counts what really happened: existing customers who ask about an old order are left out, a bare link isn't "Wanted to buy", a number counts wherever it came from, and "Mark ordered" counts as confirmed (`Leads::Funnel`).

**Done and deployed (2026-12-31, commit `3b55a6f`):**

- The bot told a customer a made-up rupee price for a link it couldn't read. Any amount the AI writes itself is now replaced (`Workflow::ReplyGuardrails`), and UK sites such as `uk.example.com` and `example.com/uk/` are recognised, so an unread price gets the screenshot request.

**To decide with the owner:**

1. The lead closes when the pause ends, so the bot forgets an order the team is still working on.
2. Answers the team types by hand again and again: the bank account number and UK shops other than Amazon. Delivery charges and the postcode are done.
3. An item the customer only describes in words is saved with the order type "unknown", until its link arrives.
4. When a customer unsends a message, the app keeps it and its saved files.

---

### 22. Smaller findings from the local chat review

**Status:** open, agreed 2026-12-20 to discuss after item 21.

1. Boots, Selfridges, Harrods, Next and Allbirds links gave no price. Check with real product links.
2. Link items whose price couldn't be read have no name, so the team sees only a URL.
3. Text and a photo sent a second apart get two replies.
4. Code-added lines don't follow the customer's language, and an English question once got a Roman Urdu answer.
5. The bot asks for two details at once ("your city and full address").
6. Abuse in Punjabi isn't caught.
7. A UK link was called "in stock", with in-stock delivery times.

---

### 12. In-stock products

**Status:** blocked, waiting on the product owner, who will build the way products get into the app. Also needs item 1.

**Detailed plan:** [plans/in-stock-products.md](plans/in-stock-products.md).

**Goal:** a list of what we have in stock, so the bot can suggest items itself and customers pick more items per chat. Today it only knows the items a customer sends.

**Next steps:** once products can get into the app, build the `products` table and Products page, then give the AI matching products in its prompt.

---

## Done

### 21. Made-up products, promised pictures, off-topic and angry chats

**Status:** done, 2026-12-20.

**Goal:** four problems found in the local chats, all still happening on the current code:

1. The bot makes up products and stock ("our best sellers are…", "we have a range of wallets"), though the prompt forbids it.
2. It promises to send pictures, which it can't do, again and again.
3. It answers questions that have nothing to do with the shop ("what's 1-1?").
4. A frustrated customer is never handed to the team: the bot keeps apologising.

**Resolution (2026-12-20):** the AI reports a `topic`, and browsing, pictures, off-topic and frustrated messages get fixed replies (`Dms::TopicReply`). Picture requests and frustrated customers go to the team. Pictures and anger are also caught in code, and `Workflow::ReplyGuardrails` replaces stock claims and picture promises the AI still writes. Found on the same day in production: a bare "update?" got "Would you like to order it?". It is now an order question, answered without the AI.

---

### 19. Customers merged into Chats, Leads as an order list

**Status:** done

**Goal:** Customers, Chats and Leads showed the same people. Each customer has exactly one chat, and a lead is one visit.

**Resolution (2026-12-17):** Customers is gone from both menus. A chat now shows the customer's details, this visit's items and past visits (`shared/_past_visits`); the admin chat also has their comments and the delete button. `/customers` and `/admin/customers` redirect to the chat; only the edit form is left. Leads on both sides is an order list (`Lead.for_list`, `shared/_lead_list`, `shared/_lead_card`): open leads ready first with Past for closed ones, a stage filter, a search, and Mark ordered on each wanted item (admin gained `mark_ordered`). `LeadsHelper` picks admin or business links for the shared partials. Commit `59e2508`.

### 18. Cleaner dashboards

**Status:** done

**Goal:** the admin dashboard and the business Home show what needs a person and whether the bot is working, without old columns.

**Resolution (2026-12-17):** the admin dashboard has a health row (replies sent or drafts, Instagram connection, last webhook, failed replies in 24 hours), today's counts, ready leads, chats the team has, open leads by stage and the latest chats with their last message. The Disposition column and the unused "needs attention" query are gone. The business Home shows the same lists, counts chats waiting on a reply and warns when replies are drafts. Shared pieces: `shared/_ready_leads`, `shared/_team_chats`, `shared/_lead_funnel`, and `InstagramMessage.latest_by_conversation`. Item 4's funnel with tokens is still open. Commit `1b59260`.

### 17. Made-up answers from the live DM test

**Status:** done

**Goal:** the bot never states things the business didn't write. Three were seen in the second live DM test (item 16).

- Cash on delivery offered when the FAQ didn't allow it: the prompt names ways to pay and advance amounts as things never to invent, and `Workflow::ReplyGuardrails` replaces a way to pay the business notes don't mention.
- "The price is shown in our post" for a post with no price: a prompt rule, and the guardrails replace that claim when `Instagram::OwnPostDetails` found no price.
- "Arrives in Lahore" while the saved city was still unconfirmed: a prompt rule, and the guardrails leave out saved details not confirmed in this visit unless the customer names them.

**Resolution (2026-12-17):** done as above. A new eval chat checks that a delivery question doesn't name a saved city.

Found in the third live DM test (2026-12-17): the AI asked for the WhatsApp number after payment questions with no item wanted, so the code now drops an early number, address or confirm question. A made-up "priced at Rs 4,200" for a post with no price got past the price rule, which now also catches "priced" and "costs".

Also from the third live DM test (2026-12-18): the cash on delivery answer said "larger orders need an advance", as if small ones need none, and a JazzCash answer once left out the Bank of Punjab account. The one long payment FAQ is now four short ones (confirming an order, advance payment, cash on delivery, and JazzCash, Easypaisa and bank transfer), and the prompt says not to shorten a business answer so that it loses a condition. After the change all 14 runs of the cash on delivery and JazzCash chats gave a correct answer, against 2 of 6 with the long answer only reworded.

### 16. Confirm saved details, and button follow-ups

**Status:** done

**Goal:** follow-ups from the live button test (item 15): a returning customer's old details are never used without asking, and the city buttons show at the right moments.

**Resolution (2026-12-17):**

- Saved details need confirming in each visit. `leads.confirmed_details` holds the ones given or confirmed in that visit. The bot asks "same as last time?" with "Yes, same" and "Change them" (`confirm_details` buttons, `asked: confirm`), and the AI reports `use_saved_details`. Asked twice with no answer, the team checks them.
- The chat summary is kept, but the AI is told it may hold past visits, and `Workflow::FactsCheck` drops a city or address the new messages don't contain.
- "Other city" is its own action, `type_city`: "please type your city", with no buttons.
- A reply that asks for the number and city together shows the city buttons.
- The city buttons are 12 cities and "Other city", Instagram's limit: Peshawar, Quetta, Sialkot, Gujranwala, Hyderabad and Abbottabad were added.
- A refused detail is never asked about for confirming, so it doesn't hold the lead back.
- Fixes from the second live DM test (2026-12-17): the saved values are added by code after the guardrails, one per line. A price question alone gets no confirm question. After a changed detail the bot asks about the others instead of promising the team. A partial yes with a refusal ("same city and address, but not my number") makes the lead ready, and a question for the refused detail is dropped. A third confirm ask is dropped. The AI's history starts when the last visit ended.
- Not done, by decision: "and this one?" about a second item still counts as wanting it. The team confirms with the customer and can sell them more.

### 15. Button fixes from the live DM test

**Status:** done

**Goal:** the quick reply buttons show at the right moments and every path through them reaches the team correctly, checked in real DMs.

**Resolution (2026-12-17):**

- A typed phone number arrives as a contact card. `Workflow::Contacts::SharedContentExtractor` no longer reads it as a shared post, and `Dms::QuickReplyPicker` counts only posts, stories, ads and links as products, so no "I want this" after a number.
- Ordering an item from a past visit again: `Leads::TurnItems` numbers past items for the AI and copies one into the new lead when the customer's words point to it. The prompt only promises that the team will contact them when an item is wanted.
- The AI asks for details only once the customer wants an item, and the product buttons come before the city buttons until then. `Workflow::FactsCheck` drops an "asked" the reply never mentions.
- `Workflow::ReplyGuardrails` ends a reply after its first question instead of adding a generic line.
- A detail asked twice is settled only after the customer's next message (`Workflow::StateResolver.settled`). Before, the team was emailed in the same turn the bot asked for the city again.
- Boots, John Lewis, Selfridges, Harrods and Marks & Spencer refuse to be read, so the bigger `.com` UK shops are now in the UK allowlist and get the screenshot request.
- `script/dm_eval.rb` no longer sets a password on the account, which moved to `users`. A new eval chat checks that a price question about a link doesn't ask for the number.

### 6. Custom order price in pounds

**Status:** done

**Goal:** when a customer sends a UK product link or a screenshot of one, the bot reads the item's price in pounds and tells the team.

**Resolution:**

- Links: `CustomOrders::LinkPrice` tries schema.org JSON-LD first, then price meta tags, then an AI read of the page text, for up to 3 links a turn. `CustomOrders::PageFetcher` allows only public `http`/`https` hosts and limits redirects, time and size. Results are cached for 6 hours. Logs show only the host.
- Screenshots: the photo model returns `photo_item`, `photo_price` and `photo_currency`. `Workflow::FactsCheck` fills in a price the model wrote only in its reply.
- `CustomOrders::PriceReply` tells the customer the pound price. The handoff summary and the conversation page show it to the team. Non-UK prices follow the UK-only rule.
- Eval chats cover a UK link, two links and a screenshot.

The rupee estimate is item 2.

### 7. Smarter, cheaper DM flow

**Status:** done

**Rule:** the model understands the customer and words the reply. Code decides what counts as a lead and what the bot may never say: price, stock, delivery time and authenticity claims, dry run and Meta's 24-hour window.

**Resolution:**

- **One AI call per turn.** Code reads phone numbers, links and button taps first. `Ai::ReplyComposer` returns a strict JSON schema (`Ai::OutputValidator`), and the business content sits at the start of the prompt so it can be cached.
- **Split messages** are answered together with no timer. One worker claims the conversation, stops waiting for the AI when a newer message arrives and starts again, and restarts at most 3 times before sending.
- **Leads:** the `lead_level` column was later replaced by `leads` and `customer_items`, which track every item a customer asks about. Only ready leads are handed over.
- **No nagging:** the bot asks for each detail at most twice and never after a refusal. It sends one follow-up, 2 hours after asking for a phone number or city or 4 hours after a product came up, outside quiet hours and inside Meta's window.
- **Model fallback:** `dm_settings.ai_models` lists the models in order (DeepInfra, then Groq's free tier). A limited or failing model is skipped for a while. `gpt-oss-20b` missed buyers in the eval, so it is the backup.
- **Voice notes** are transcribed (`Ai::VoiceTranscriber`) and treated as typed text.
- **Buttons:** quick replies in `dm_quick_replies`. Taps are answered without an AI call, except `ask_ai`.
- **Limits:** 20 AI replies an hour per conversation, and an 800-token output limit.

See `README.md` for how each part works now.

### 8. Cleanup pass

**Status:** done

**Goal:** one place for each setting, and no code, columns or data that nothing reads.

**Resolution:**

- All settings moved into the single `dm_settings` row and its DM settings page. The `messaging_policies` and `prompt_profiles` tables, `Policy::Resolve` and their pages were removed. `INSTAGRAM_SEND_REPLIES` stays as the one override for development and tests.
- Old chat state fields, `lead_level`, unused methods, unused columns, the old Facebook connection and the payload fallbacks were removed.
- Removed `jbuilder`, `json-schema`, `byebug`, `solid_queue`, `kamal` and their config.
- Every DM now goes through `Dms::Sender`, and external logs link only through `loggable`.
- Conversation dispositions that neither the bot nor an admin can reach were turned off (`Status::CONVERSATION_STATUSES`). `Dms::ProcessAiTurn` is split into `write_reply`, outside the lock, and `save_and_send!`, under it (2026-12-16).
- Removed four unused methods, the unused UI partials (`_button`, `_modal`, `_page_header`, `_skeleton_lines`) with the modal controller and styles, the empty `status_transitions.changed_by_id` column, and the `capybara` and `selenium-webdriver` gems (2026-12-16).

**Decided:** business details stay in the repo (see `CLAUDE.md`). They are not private.

### 9. Chat state in typed columns

**Status:** done (2026-12-16)

**Goal:** replace the `conversation_state` JSON, which kept keys nothing read, with typed columns.

**Resolution:** the conversation now has `stage`, `refused`, `ask_counts`, `last_asked` and `inappropriate_quiet` columns, with check constraints on `stage` and `last_asked` (migration `20261216180000_move_chat_state_to_columns`). `routing_status`, `human_review_recommended`, `ready_for_human_followup` and `conversation_kind` are gone. The dashboard status follows the stage (`STATUS_BY_STAGE`), and the language comes from the contact. Commit `733b1e5`.

### 10. One way to hand over a request for a person

**Status:** done (2026-12-16)

**Goal:** a customer who asks for a person gets the same handover, whether code or the AI notices it.

**Resolution:** clear phrases ("real person", "kisi bande se baat") are caught without the AI inside the AI turn, so they still work at the AI reply limit. Single words such as "support" no longer pause the bot. The AI's `wants_human` catches other wordings. Both get the same fixed reply in the customer's language (`Dms::PersonRequest`). `Messaging::HumanEscalationDetector` and the separate English-only path in `Dms::ProcessInbound` are gone, and comments use the same phrases. Commit `a371d48`.

### 11. Readability pass

**Status:** done (2026-12-17)

**Goal:** make the whole app follow the readability rules in `docs/code.md`.

**Resolution:** every file under `app/`, plus `script/dm_eval.rb`, was checked against the rules. One-use helpers, `tap`, `send`, splats and dense chains were replaced with plain code. Repeated blocks became one table or method (`Status` seeding, `InstagramConversation#status_and_disposition`). Removed code nothing used: the JSON API error handling in `ApplicationController` and its error classes, `public_route?`, `Config::JsonParsing`, `Batch#assistant_input`, a duplicate city key in `DetailExtractor` and unused scopes. `LinkQualityEvaluator.uk_shop?` replaces a mix of strings and booleans. Behaviour is unchanged. The full suite passes, and the AI gets byte-for-byte the same prompts.

### 13. Admin and business pages

**Status:** done (2026-12-17)

**Goal:** a full dashboard for the people running the app, and a stripped-down one for the business, each with its own login.

**Resolution:** everything that was on the dashboard moved under `Admin::` at `/admin`. Logins moved off `instagram_accounts` into `users` with an `admin` or `owner` role; the old login became the first admin. The business's `owner` login lands on `/` (`Consumer::`): Home, Leads with items (mark ordered, edit), Chats (take over, hand back, end visit, edit the summary), Customers, Knowledge as plain FAQ and policy forms, and Buttons. Admins add the business login on `/admin/users`. One business for now; multi-tenant is item 5. `instagram_accounts.password_digest` is no longer read and can be dropped with the owner's OK.

### 14. New look for the pages

**Status:** done (2026-12-17)

**Goal:** a modern look, picked from three mockups: design C, a dark sidebar with one pink accent.

**Resolution:** every page uses one layout, `layouts/application`, styled only with Tailwind utilities and a few `ui-*` classes in `app/assets/tailwind/application.css`. Shared pieces are the `shared/ui` partials, `shared/_items_table`, and `button_class` and `badge_class`. The old `stylesheets/application.css`, its class names, the dark-mode toggle and the duplicate item tables are gone. The business pages came first (2c6df1f); the admin, login and legal pages followed.

---

## Dropped

Nothing yet.
