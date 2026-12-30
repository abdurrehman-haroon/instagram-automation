# Instagram Sales Assistant (Single Account)

Rails 8.1 app that runs the DMs and comments of one Instagram Professional account:

- Answers DMs, collecting a product reference, phone number and city
- Hands the conversation to the team by email when the customer is ready or asks for a person
- Replies to comment questions with a "please DM us" message
- Gives the business its own pages for leads, chats, knowledge and buttons, and admins a full dashboard under `/admin`

It is in development and not released yet.

More docs: [`docs/code.md`](docs/code.md) (stack and coding rules), [`docs/plan.md`](docs/plan.md) (agreed work and its status) and [`CLAUDE.md`](CLAUDE.md) (rules for working in the repo).

## How it works

### DMs

1. Meta posts to `POST /webhooks/meta/instagram`. The signature is checked and the event is stored in `incoming_webhooks`.
2. `Instagram::ProcessIncomingMessageJob` (Sidekiq) calls `Dms::ProcessInbound`, which records the message.
3. `Dms::ProcessAiTurn` groups messages sent close together and works under a lock on the conversation:
   - Code reads phone numbers (from any country, `Workflow::Contacts::DetailExtractor`), links and tapped buttons itself
   - `Ai::ReplyComposer` makes one AI call that understands the messages and words the reply, with all the business content from Knowledge. `Ai::OutputValidator` holds its strict JSON schema
   - `Workflow::StateResolver` decides from those facts what is known and how good a lead this is
4. `Dms::Sender` sends it through the Graph API. Failed replies are saved and shown as "Not sent".

A UK link whose page can't be read gets a request for a screenshot of the price. This covers any `.uk` site, the UK side of a worldwide shop (`uk.example.com`, `example.com/uk/`) and the big UK shops on `.com` addresses listed in `Workflow::LinkQualityEvaluator`, such as Boots, John Lewis, Selfridges, Harrods and Marks & Spencer, which refuse automated readers. Links from other sites are left to the AI.

Every picture of a product is answered with a request for its UK website link too, so the team doesn't have to search for it (`Dms::UkLinkRequest`). It is added in code, in the customer's language. It is left out for receipts and other pictures that aren't a product, for a price in rupees (one of our own posts), when a link came with the picture, and for the screenshot the bot asked for itself. The link then goes on the picture's item, matched by name or by the AI (`Leads::TurnItems`), so the item isn't listed twice.

Sizes, colours and shades are saved per item. Several items described in one message ("the foundation in 22N and the concealer in 12B") become separate items, each with its own shade.

Photos go to a separate vision model (`vision_models` in DM settings), which describes them for the team. The bot never identifies a product from a photo. If the vision model fails, the bot answers from the text alone. Instagram's links to photos and voice notes expire, so `Instagram::SaveMediaJob` saves a copy of each one a customer or the team sends (Active Storage, on the server's disk). The same goes for shared posts, videos, GIFs, PDFs, ads and stories of ours a customer replies to; a customer's own story is only linked, because Meta doesn't allow keeping it. A reel comes as a link, so its caption is shown with Instagram's own player (`Instagram::SharedMedia`). Both chat pages show all of this, and `ChatMediaController` serves them only to someone signed in, and deleting the customer deletes them. Tapped buttons are treated like typed messages. Reactions are shown on the message and never get a reply.

### When something fails

When the AI provider's rate limit is reached, the reply waits as long as the provider asks. Other temporary problems are retried for about two minutes (`RetriesThenAlerts`). After that, or straight away if Meta rejects the message for good, the team is emailed, at most once an hour per conversation. Sends that timed out are not retried, because they may have arrived.

`Instagram::CheckConnectionJob` checks the Meta connection every 6 hours. If it is broken or expires within a week, the team is emailed at most once a day and every dashboard page shows a warning.

### Can't find the link

A customer who can't find an item's link gets a fixed answer (`Dms::CantFindLink`): look on Amazon UK, and enter our UK postcode when it asks for a location. If it isn't there either, they send a screenshot or the full name and the team looks for it. The postcode is read from the FAQ that mentions Amazon, so it is changed on the Knowledge page.

### Shared reels

Instagram gives a reel's caption and link, but not whose it is. `Instagram::SharedReels` looks the link up in our own media: our reel counts as our post, with its items and prices. Another page's reel is never said to be in stock; the bot asks which item they want and for its UK link or a screenshot.

### Sign-off

Every bot DM ends with "– Faradini Assistant 🤖", so customers can tell it from the team, who answer in the same chat. `Dms::Sender` adds it as the message goes out; the saved message and the dashboards don't have it. The bot's first message introduces the assistant instead, and public comment replies have no sign-off.

### Personal and test chats

The owner's friends and family write to the same account. The team marks such a chat as **Personal**, on the chat page or on Home (`InstagramContact#kind`):

- The bot never writes there: no replies, follow-ups or comment replies, and no AI calls. Messages are still saved.
- It is left out of the leads, the home page counts and "Where customers stop" (`from_shoppers`), and is listed under Chats, Personal.
- "This is a customer" undoes it. The bot answers from their next message.

A chat marked **Test** is the team trying the bot: it is answered like a customer's, but left out of the leads and numbers, and listed under Chats, Tests.

A chat nobody marked can look personal (`maybe_personal_at`): the AI says the message is from a friend (`Dms::PersonalChat`), or the account wrote first and only shared reels. The bot then stays quiet, Home asks "Are these chats personal?", and the chat isn't counted meanwhile. Anything about an item, link, order or the team is still answered and clears the mark, and someone with a lead, or marked as a customer or test, is never taken for a friend.

### Leads

A conversation is **interested** (wants a product), **contactable** (gave a phone number) or **ready** (the order is complete and the team can take it). The team is emailed once per lead, when it is ready.

Once the bot has everything it needs, it shows the customer the whole order and asks if it is correct (`Dms::OrderCheck`): each item with its size or colour and quantity, the address and the WhatsApp number. Missing details are left out, and prices are never shown, because the team confirms those. A long order is shortened to fit one Instagram message.

| The customer | What happens |
|---|---|
| Says yes, in any wording, or 👍 | The order is confirmed, the lead is ready and the team takes over |
| Changes, adds or removes something ("remove 2", "not the bag") | It is saved and the new order is shown |
| Says only "no" | The bot asks what they would like to change. The order is not cancelled |
| Asks something | It is answered, with a short "is everything correct?", at most twice |
| Removes everything | Nothing is confirmed, and the bot asks what they are looking for |
| Doesn't answer for 30 minutes | The team is emailed the order, marked as not confirmed (`Instagram::UnconfirmedOrderJob`). The bot stays on, so a later yes still confirms it |

An item the customer only described or sent a picture of is saved straight away, and its UK link is asked for with the order. They can say yes without it: the team then sees "Link missing" on the lead and in the email. When the AI forgets to report a described item, their words are read once more (`Ai::DescribedItems`).

Plain answers ("yes", "theek hai", "no", "remove 2") are read in code, only right after the bot asked, and the AI reads the rest (`order_ok`). Each order check remembers exactly what it showed, so only the order the customer saw can be confirmed. The team and the customer can both change the quantity of an item; it is 1 unless they say otherwise.

The confirmation is a fixed text in the customer's language (`Dms::OrderConfirmedReply`): the wanted items, one per line, and that the team will contact them for payment and delivery. The AI's own reply is kept only as an answer to what they asked: its questions and its words about the team or confirming are dropped.

Items from the customer's past visits are listed for the AI after this visit's items, numbered. When the customer asks for one again, by name or as "the same one", it is copied into the new lead as wanted (`Leads::TurnItems`). The customer's words must point to it, because the model sometimes picks a past item nobody mentioned. Only a ready lead or a request for a person pauses the bot.

#### Details added by the team

The team can type in a customer's phone, city and address on the dashboard. The Customer box on the lead and chat pages says in small grey words who added each one: "from chat" (the bot) or "added by team" (`InstagramContact#details_by`). It follows the last change, and is blank for details saved before 2026-12-30.

What the team adds counts as given (`InstagramContact#save_from_team`): the open lead moves to contactable when it gets a number, a refusal of that detail is forgotten, and the bot doesn't ask for it. The lead isn't ready until the customer has been shown the order. A closed lead stays as it is.

### Follow-ups

When the bot has asked for a phone number or city, or a product came up, it books one follow-up (`Instagram::FollowUpJob`) for 2 or 4 hours later. It is a fixed message in the customer's language, sent only if nobody has written since, there was no refusal or handoff, it is outside the quiet hours and Meta's 24-hour window is still open.

The bot asks for each detail at most twice and never after a refusal. A detail asked twice is left to the team only once the customer's next message doesn't give it, so the team is never handed a lead while the bot is still asking for its city. The bot asks for details only once the customer wants an item; a price question alone is answered and followed by "would you like to order it?". If the AI asks for the number or address (or to confirm saved details) before any item is wanted, the code drops that question. The city may still be asked, for a delivery question. When a reply has more than one question, it ends after the first. After one polite answer to an abusive message, it stays quiet until a normal one arrives.

### Message types

Each message has a `message_type`: `text`, `button_tap`, `voice_note`, `image`, `video`, `story_reply`, `story_mention`, `shared_post`, `ad_reply` (the chat started from an Instagram ad), `file`, `follow_up` or `other`. It is set when the message is saved, shown as a badge on the conversation page, and the conversation list can filter by it. Messages saved before the column existed are filled in with `bin/rails messages:backfill_types`.

### Buttons

Replies can carry Instagram quick-reply buttons, edited on the dashboard's Buttons page (`dm_quick_replies`). `Dms::QuickReplyPicker` chooses them:

- After one of our posts, a story, an ad or a product link, until the customer says they want an item: "I want this" and "I have a question". These come first, even when the reply also asks for a detail.
- When the reply asks whether to use the details saved from a past visit: "Yes, same" and "Change them".
- When the reply asks for the city, alone or with the number: 12 common cities and "Other city" (Instagram shows at most 13).
- Nothing else: no buttons after "Other city" (they type it), a reply to a message, a contact card (Instagram turns a typed phone number into one) or a handoff.

A tap is answered with a fixed reply and no AI call (`Dms::QuickReplyAction`), except buttons whose action is `ask_ai`, which reach the AI as typed text. "Other city" asks them to type it, "Yes, same" confirms the saved details and "Change them" asks for the new ones. `Workflow::FactsCheck` counts a city, number or address as asked only if the reply mentions it, so a reply like "would you like to order it?" never gets the city buttons. `db/seeds/dm_quick_replies.rb` adds the defaults without touching edited ones.

### Returning customers

A customer's number, city and address are kept between visits, but they may have changed. Each lead keeps the details confirmed in its own visit (`leads.confirmed_details`): any detail the customer gives counts. A saved one counts only once they say it is still right: the bot asks "Should we use your details from last time?", lists them, and shows "Yes, same" and "Change them". The lead is ready only when every detail is given, confirmed or settled. The code adds the saved values to the question, one per line. Any address they give is enough, even a short one such as a house number and area: the team checks it with them. If the AI asks again, in the same reply, for a detail just given ("the complete address, with the street"), the code drops that question. A detail they refuse isn't asked about, and the code drops a reply that asks for it anyway: "same city and address, but I don't want to share my number" makes the lead ready with the city and address. A plain "same" or "yes" right after the question counts as yes even if the AI misses it, unless they also ask to change something. After they change one detail, the bot asks about the others instead of promising that the team will be in touch. If they ignore the question twice, the team checks the saved details, and the code drops a third ask. Refusals and asks belong to one visit: they are cleared when it ends, so a returning customer is asked again, once.

The AI sees saved details as unconfirmed, and their values only once the customer wants an item, so a price question gets no confirm question; if the AI asks one anyway, the code drops it and asks "would you like to order it?". The AI's history starts when the last visit ended, so it can't quote an old address; past visits reach it only through the summary, and `Workflow::FactsCheck` drops a city or address the new messages don't contain.

A saved detail the customer hasn't confirmed in this visit is kept out of every other reply too: the guardrails cut an unconfirmed city out of a sentence ("delivery to Lahore takes…" becomes "delivery takes…") and drop a sentence with an unconfirmed number or address. A detail the customer names in their new messages is not held back.

### DM settings

Every setting lives in the single `dm_settings` row, edited on the dashboard's DM settings page: whether replies are sent and which AI models to use, in order (the next is used while one is limited, out of credit or down), how many AI replies one conversation gets an hour, the follow-up timings and quiet hours, the voice note settings, how many earlier messages the AI sees and any extra rules for it. `db/seeds/dm_settings.rb` creates it.

The settings also name another of the business's Instagram pages and its topics, such as furniture. A question about one of those topics, in the text, a voice note or the title of the post or ad replied to, gets a fixed reply with that page's link and no AI call (`Dms::OtherPageRedirect`). The AI also reports `other_page` when the customer describes such an item in other words. These chats are not leads and get no follow-up. The feature is off while the username is blank.

When an existing customer asks about an order they already placed (where it is, when it arrives, their balance), the AI reports `existing_order`. They get a fixed reply (`Dms::OrderStatusReply`) and the chat goes to the team, who know the order. They are never asked for their number again. A message that is only "update?", "any update?" or "order status" is caught without the AI and gets the same reply, and so are clear questions about a parcel on its way ("still waiting for my order", "have you shipped the bag?"). When the bot would ask what they are looking for but the team wrote in the chat in the last 14 days, the chat goes to the team with this reply instead.

The AI also reports the message's `topic`. Four topics get a fixed reply in the customer's language instead of the AI's (`Dms::TopicReply`), because the AI handled them badly:

| Topic | When | Reply |
|---|---|---|
| `browsing` | They ask what we sell, our best sellers or to see options | Points to our posts and highlights, and UK orders. No lead. |
| `pictures` | They ask for pictures of an item | The team will send them. The chat goes to the team. With no item yet, the browsing reply. |
| `off_topic` | Nothing to do with the shop, such as maths or jokes | "I can only help with Faradini orders". No lead. |
| `frustrated` | They are angry with the bot or the service | An apology, and the chat goes to the team. |

Picture requests and anger are also caught in code (`TopicReply.pictures_asked?`, `TopicReply.frustrated?`), since the AI misses them. Anger counts only after the bot has replied, and not from someone whose last message was already abusive: that's a troll, who gets one polite decline and then silence.

When the code drops a question for a detail asked too early and no item is known yet, it asks what they are looking for instead of "Would you like to order it?".

When a customer shares one of the business's own posts, `Instagram::OwnPostDetails` reads its caption from Instagram and gives the AI one line per item with its colour, size and price, such as `Price: Rs 8,700`.

A post can show several items. `Instagram::PostCaption` splits the caption into items: a name line followed by `Color`, `Size` and `Price` lines, with or without a colon. Each priced item becomes its own numbered item in the lead, with its price and colour and size, so the customer can want one of them or all. If they say "I want this" without saying which, no item is picked and the bot asks. The bot can then answer "price?" straight away, and the reply guardrails let that amount through. Instagram only returns captions of the account's own posts, so another shop's post never gives a price. When the shared post gives no price, the guardrails replace any sentence saying the post shows one with "Our team will send you the price."

The AI never gives a price of its own: only the team does. A sentence with any other amount of money, in rupees or pounds and in any wording, is replaced with "Our team will confirm the final price and send it to you." in the customer's language. Kept are amounts from the business notes, our posts and rupee prices the team saved, and working out an advance. The website's price in pounds comes only from code (`CustomOrders::PriceReply`), always as the website's price, with the final one from the team.

`Workflow::ReplyGuardrails` also replaces a sentence claiming stock ("we have a range of wallets", "our best sellers", "we don't have…") with a pointer to our posts, and a promise to send pictures, which the bot can't do. "We have delivered…" and other things done are kept. It also replaces a sentence naming a way to pay (cash on delivery, JazzCash, Easypaisa, card or instalments) that the business notes for this reply don't mention, with "Our team will confirm the payment options."

### Voice notes

Voice notes are turned into text by a speech model before the AI turn (`Ai::VoiceTranscriber`), and the text is saved in `instagram_messages.voice_transcript`. The bot then treats it like a typed message. If a note cannot be heard, or is over the size limit, the bot asks the customer to type it. Turn this off, or change the models and size limit, in `dm_settings`.

### Comments

`Comments::ProcessInbound` acts only on questions and buying signals (`Comments::ReplyPlanner`), using fixed templates and no AI. It sends the commenter a DM (`Comments::PrivateReply`) and a short public reply pointing to it. If Meta refuses the DM, the public reply asks them to DM instead. Turn these DMs off on the DM settings page.

Meta allows one DM per comment, within 7 days, and nothing more until the person answers.

### Handoffs

The bot stops replying to a conversation when:

- the customer asks for a person, asks for pictures of an item, is frustrated with the bot, asks about an order they placed, or has given everything the team needs (the team is emailed)
- an admin activates a handoff
- someone on the team replies by hand from Instagram (no email)

It resumes `cool_off_period_hours` after the last human reply (default 4, set in the business content profile), or when an admin resolves the handoff. `Instagram::ResetExpiredHandoffsJob` checks every 10 minutes, scheduled by sidekiq-cron in `config/schedule.yml`.

The bot never answers messages sent during the pause, and nobody is emailed about them: they were for the team. It answers again when the customer next writes. The team is emailed only if a customer asked for a person and nobody replied. Meta blocks replies more than 24 hours after the customer's last message.

A customer who asks for a person gets one fixed reply in their language (`Dms::PersonRequest`). Clear phrases such as "real person" or "kisi bande se baat" are caught without the AI, so this works even at the AI reply limit; the AI reports `wants_human` for other wordings. Single words such as "support" or "admin" don't count, because they turn up in ordinary questions. Comments asking for a person are not answered, and the team is emailed.

Instagram's own automated replies (such as instant or away messages) look the same as a human reply, so turn them off or they will pause the bot.

### Dry run

Set `INSTAGRAM_SEND_REPLIES=false`, which overrides everything, or untick "Send replies to Instagram" on the DM settings page. DMs are saved as drafts and comment replies are recorded as skipped. Nothing is sent to Instagram.

## Logins and pages

Logins are `users`, with one of two roles:

| Role | Lands on | Can open |
|---|---|---|
| `admin` | `/admin` | Everything: the business pages, plus DM settings, comments, webhooks, Sidekiq, connecting Instagram and Logins |
| `owner` | `/` | The business pages only: Home, Leads (mark items ordered), Chats (take over, hand back, end visit, edit the summary and the customer's details), Knowledge and Buttons |

The two start pages:

- **Admin dashboard** (`/admin`): whether replies are sent or saved as drafts, the Instagram connection, the last webhook and failed replies in the last 24 hours; today's new chats, customer messages, bot and team replies and comments; leads ready for the team, chats the team has, open leads by stage, and the latest chats.
- **Leads** (both sides): an order list. Open leads come first, ready ones at the top, each with the customer's phone and city and the items they want, which can be marked ordered there. Closed leads are under Past.
- **Chats** (both sides): one per customer, so there is no separate Customers page. A chat shows the customer's details (editable), this visit's items and their past visits; the admin chat also shows their comments and can delete the customer. Old `/customers` links go to the chat.
- **Business Home** (`/`): leads ready for the team, chats the team has (marked "Needs a reply" when the customer spoke last), today's new chats and messages, and open leads by stage. It warns when replies are saved as drafts. "Where customers stop" (also on the admin dashboard) is a left-to-right flow chart (`JourneyHelper`) of how many customers messaged, asked about an item, wanted it, gave a number, saw their order and confirmed it, over 7, 30 or 90 days (`Leads::Funnel`). Under each step: how many stopped there, how long they have been quiet (the middle one), and how many for over a day. "Gone quiet" is everyone without a confirmed order who hasn't written for a day. "Wanted to buy" needs the customer to say so, not only send a link (`leads.wanted_at`). "Gave their number" is anyone who wanted an item and has a number saved, also when the team added it or the lead is closed. "Confirmed" is a yes to the bot, or an item the team marked ordered. Customers who only asked about an order they already placed (`asked_about_order_at`) are named above the chart instead of counted in it.

There is one business for now, so one owner login. The first visit creates the first admin (`/setup/new`, once). Admins add the business login on `/admin/users`. Team alert emails link to the business's chat page.

Admin pages are under `Admin::` (`app/controllers/admin/`). The business pages are under `Consumer::` (`app/controllers/consumer/`) at the top level of the URL. Both sides share one layout, a dark sidebar styled with Tailwind; Puma rebuilds the Tailwind file while developing. Their Buttons page reuses the admin controller with its own views.

## Security and privacy

- All pages need a login except the webhook, login, first-time setup, legal pages and Meta's data deletion callback.
- Meta access tokens are encrypted in the database with keys derived from `secret_key_base`. If that changes, reconnect Instagram.
- `POST /meta/data_deletion` verifies Meta's signature and records the request. If it matches the connection, the account is disconnected and its tokens are erased. The admin is emailed, and conversation history is left for them to review.

## Meta app setup

The app uses Meta's [Unified Login](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started), so no Facebook Page is needed. An app that only serves your own Instagram account does not need App Review. Meta's webhook docs do say that `comments` notifications need Advanced Access, so test those with a real comment.

1. The Meta app must be owned by a business portfolio and use Facebook Login for Business.
2. On the app's Instagram webhook object, set the callback URL to `/webhooks/meta/instagram` and select `messages`, `messaging_postbacks`, `message_reactions` and `comments`. Publish the app, or Meta sends no webhooks.
3. Open Instagram > API setup with Unified login and create a configuration with `instagram_basic`, `instagram_manage_messages` and `instagram_manage_comments`. Choose a token that does not expire, if offered.
4. Add your Instagram account there, accept the invite on Instagram, generate a token and paste it in Instagram Settings. Connecting also subscribes the account to the webhooks.

To sign in with a button instead of pasting a token, set the configuration's redirect URL to `META_REDIRECT_URI` and put its ID in `META_LOGIN_CONFIG_ID`.

## Environment variables

Required:

- Meta: `META_APP_SECRET`, `META_WEBHOOK_VERIFY_TOKEN`, and for the sign-in button `META_APP_ID`, `META_LOGIN_CONFIG_ID`, `META_REDIRECT_URI`
- AI: `DEEPINFRA_API_KEY` and `GROQ_API_KEY`. At least one is needed. Every model in DM settings is written as `provider:model`, such as `deepinfra:openai/gpt-oss-120b`, and a model whose provider has no key is skipped. DeepInfra goes first; Groq's free tier is the fallback.
- Public pages: `PUBLIC_CONTACT_EMAIL` (contact address on the privacy, terms and data deletion pages)
- Email: `SMTP_ADDRESS`, `SMTP_DOMAIN`, `SMTP_USERNAME`, `SMTP_PASSWORD`
- Production: `APP_HOST`, `APP_DOMAIN` (Caddy), `IG_SCHEDULER_DATABASE_PASSWORD`, and `RAILS_MASTER_KEY` or `SECRET_KEY_BASE`
- `start_ig_scheduler.sh` only: `NGROK_AUTHTOKEN` (leave empty to run without receiving Instagram messages)

Optional, with defaults:

- `META_WEBHOOK_APP_SECRET` (extra secret accepted for webhook signatures)
- `META_GRAPH_BASE` (`https://graph.facebook.com`), `GRAPH_API_VERSION` (`v27.0`)
- `GROQ_BASE_URL` (`https://api.groq.com/openai`), `GROQ_MAX_TOKENS` (`800`, includes the model's reasoning), `AI_TEMPERATURE` (`0.2`)
- `INSTAGRAM_SEND_REPLIES` (`true`)
- `AMAZON_UK_POSTCODE`: the postcode the business content seed puts in the Amazon FAQ. The seed has a made-up one without it
- `MAIL_FROM`, `MAIL_FROM_NAME`, `SMTP_PORT` (`587`), `SMTP_AUTHENTICATION` (`plain`)
- `REDIS_URL`, `SIDEKIQ_CONCURRENCY`, and `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_USER`, `POSTGRES_PASSWORD`

## Run locally

With Docker and an ngrok tunnel (this stops whatever is using ports 3000 and 4040):

```bash
./start_ig_scheduler.sh
```

Without the script, you need Ruby 3.3.4. Docker Compose exposes Postgres on port 5433 and Redis on 6380, so set `POSTGRES_PORT=5433` and `REDIS_URL=redis://localhost:6380/0` in `.env`.

```bash
docker compose up -d postgres redis
bin/rails db:prepare
bin/dev
bundle exec sidekiq -C config/sidekiq.yml   # in another terminal
```

Then open `/setup/new` to create the admin login, connect Instagram from `/admin/instagram_settings`, and add the business login on `/admin/users`.

## Tests

Run them in the running web container, on the test database and a spare Redis slot:

```bash
docker compose exec -e RAILS_ENV=test -e REDIS_URL=redis://redis:6379/15 web bin/rails test
```

Add a file path to run one file. See [`docs/code.md`](docs/code.md#tests) for the eval chats.

## Production setup

Production runs on one Linux server with Docker. `docker-compose.prod.yml` runs Caddy (HTTPS), the web app, Sidekiq, Postgres and Redis, configured by `.env.production` in the checkout on the server. Caddy serves `APP_DOMAIN` and redirects `www`.

Production uses its own Meta app, set up as in Meta app setup with the production domain: callback `https://<APP_DOMAIN>/webhooks/meta/instagram`, redirect `https://<APP_DOMAIN>/oauth/meta/callback`, and the privacy, terms and data deletion pages. The local app uses a separate Meta app and test account, so local testing never touches the real account.

Compose needs `--env-file .env.production`, or the database password is blank. On the server:

```bash
alias prod='docker compose --env-file .env.production -f docker-compose.prod.yml'
prod up -d --build
prod exec web bin/rails db:prepare   # first time: all three databases; then db:migrate after each deploy
prod exec web bin/rails db:seed      # business content and settings
```

`db:prepare` creates the main, cache and cable databases and loads their tables. If the cache or cable database exists but is empty (replies then fail with `relation "solid_cache_entries" does not exist`), load it once. Only do this on an empty database, because it replaces its tables:

```bash
prod exec -e DISABLE_DATABASE_ENVIRONMENT_CHECK=1 web bin/rails db:schema:load:cache db:schema:load:cable
```

Then open `/setup/new` for the admin login and connect Instagram from `/admin/instagram_settings`. If Meta's login page fails, generate a token in the Meta app's API setup and paste it there instead.

To deploy a change: `git pull`, then `prod up -d --build` and `prod exec web bin/rails db:migrate`. Migrations are not run automatically.
