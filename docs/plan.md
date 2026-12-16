# Plan

Every piece of work we have agreed to do, with its status and how it ended. This file replaces the separate plan and design docs.

## How to use this file

- When we decide to do something ("we will do this"), add it under **Open** with a goal and the next steps.
- When work starts, move it to **In progress**. When it is finished, move it to **Done** and write a **Resolution**: what was built, the main files and the date.
- If we drop an idea, move it to **Dropped** and say why.
- Keep each entry short. Explain how the finished feature works in `README.md`, not here.
- Use dates like 2026-12-16. Never add customer data or secrets (see `CLAUDE.md`).

Status: `open`, `in progress`, `blocked` (waiting on someone), `done` or `dropped`.

| # | Item | Status |
|---|---|---|
| 9 | [Chat state in typed columns](#9-chat-state-in-typed-columns) | in progress |
| 1 | [Connect the real Instagram account](#1-connect-the-real-instagram-account) | open |
| 2 | [Custom order price in rupees](#2-custom-order-price-in-rupees) | blocked |
| 3 | [Business content answers](#3-business-content-answers) | blocked |
| 4 | [Measure the DM funnel](#4-measure-the-dm-funnel) | open |
| 5 | [Multi-tenant: several accounts](#5-multi-tenant-several-accounts) | open |
| 6 | [Custom order price in pounds](#6-custom-order-price-in-pounds) | done |
| 7 | [Smarter, cheaper DM flow](#7-smarter-cheaper-dm-flow) | done |
| 8 | [Cleanup pass](#8-cleanup-pass) | done |

---

## In progress

### 9. Chat state in typed columns

**Status:** in progress (2026-12-16)

**Goal:** replace the `conversation_state` JSON, which kept keys nothing read, with typed columns on the conversation: `stage`, `refused`, `ask_counts`, `last_asked` and `inappropriate_quiet`. The chat's language comes from the contact.

**Next steps:** finish the migration (`db/migrate/20261216180000_move_chat_state_to_columns.rb`) and the services and tests that read the state, then mark this done with a resolution.

---

## Open

### 1. Connect the real Instagram account

**Status:** open

**Goal:** the local app is connected to a test Instagram account, not to faradini.pakistan. Until the real account is connected, customers' DMs don't reach the bot and prices can't be read from the business's own posts, because Instagram only returns captions of the connected account's posts.

**Next steps:**

1. Add faradini.pakistan in the Meta app's Instagram API setup, accept the invite on Instagram and connect it in Instagram Settings (README, Meta app setup, steps 3 and 4).
2. Check that webhooks arrive and that `Instagram::OwnPostDetails` reads a real caption.
3. Keep sending off at first (`INSTAGRAM_SEND_REPLIES=false`) and read the drafted replies before turning sending on.

### 2. Custom order price in rupees

**Status:** blocked, waiting on the product team for the formula.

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

**Status:** blocked, waiting on the product team.

**Goal:** short, correct answers in Knowledge for delivery time and charges, payment, returns, order steps and tracking. All of it goes into every AI reply, so keep it short.

**Next steps:** enter the answers on the dashboard's Knowledge page, then copy them into `db/seeds/instagram_account_business_content.rb`.

### 4. Measure the DM funnel

**Status:** open

**Goal:** a dashboard view of chats, then product, phone, city and handoff, with the tokens each reply used.

**Now:** each AI reply already records its prompt and cached tokens (`Ai::ReplyComposer`). Nothing shows them yet.

### 5. Multi-tenant: several accounts

**Status:** open, after item 1.

**Goal:** one app serving several Instagram Professional accounts, each in its own **organization** with its own login, business content, settings, conversations and leads.

**What Meta allows:** one Meta app can serve several accounts. Accounts with a role on the app work with Standard Access, so our own accounts need no App Review. Each has its own token, rate limits and 24-hour window. All webhooks reach the same URL, and `entry[].id` says which account. Serving accounts we don't own needs Advanced Access, App Review and usually Business Verification.

**Approach:** the `acts_as_tenant` gem and an `Organization` model.

- Every tenant table gets `organization_id` and `acts_as_tenant :organization`, so a missing tenant can't leak another organization's data.
- Requests set the tenant from the signed-in admin, webhooks from the Instagram account ID, and jobs from an organization ID passed to them.
- Tables: new `organizations` and `admins` (login moves off `instagram_accounts`). Add `organization_id` to the account, business content, contacts, conversations, messages, comments, leads, customer items, `dm_settings` and `dm_quick_replies`. It is nullable on `incoming_webhooks`, `external_logs` and `data_deletion_requests`. `statuses`, `dispositions` and `status_transitions` stay global.
- Unique indexes on Instagram IDs become scoped by organization.
- Existing data: add nullable columns, create the first organization and assign every row to it, then make the columns `NOT NULL`. No data is dropped.

**Steps:**

1. Organizations, admins and `organization_id` columns, with the data migration.
2. `acts_as_tenant` on the models, with the tenant set in requests and jobs.
3. Webhook routing by account ID.
4. Remove `InstagramAccount.singleton` and update login and first-time setup.
5. One business content seed per organization, `db/seeds/organizations/<slug>.rb`.
6. Connect a second account under a second organization and test it with sending off.

**Tests:** isolation per model, webhook routing for two accounts, and jobs running with their tenant.

---

## Done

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

**Decided:** business details stay in the repo (see `CLAUDE.md`). They are not private.

---

## Dropped

Nothing yet.
