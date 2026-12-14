# Instagram Sales Assistant (Single Account)

Rails 8.1 app that runs the DMs and comments of one Instagram Professional account:

- Answers DMs, collecting a product reference, phone number and city
- Hands the conversation to the team by email when the customer is ready or asks for a person
- Replies to comment questions with a "please DM us" message
- Gives admins a dashboard for leads, conversations, handoffs, prompts and policies

## How it works

### DMs

1. Meta posts to `POST /webhooks/meta/instagram`. The signature is checked and the event is stored in `incoming_webhooks`.
2. `Instagram::ProcessIncomingMessageJob` (Sidekiq) calls `Dms::ProcessInbound`, which records the message.
3. `Dms::ProcessAiTurn` groups messages sent close together and works under a lock on the conversation:
   - `Workflow::IntentClassifier` and `Workflow::StateResolver` decide what to say next (rules, no AI)
   - `Knowledge::Retriever` finds relevant business content (pgvector, Gemini embeddings)
   - `Ai::ReplyComposer` words the reply (Groq), using the recent messages from both sides, and `Ai::OutputValidator` checks its structure
4. `Dms::Sender` sends it through the Graph API. Failed replies are saved and shown as "Not sent".

Photos go to a separate vision model, which describes them for the team. The bot never identifies a product from a photo. If the vision model fails, the bot answers from the text alone. Tapped buttons are treated like typed messages. Reactions are shown on the message and never get a reply.

### When something fails

Temporary problems are retried for about two minutes (`RetriesThenAlerts`). After that, or straight away if Meta rejects the message for good, the team is emailed, at most once an hour per conversation. Sends that timed out are not retried, because they may have arrived.

`Instagram::CheckConnectionJob` checks the Meta connection every 6 hours. If it is broken or expires within a week, the team is emailed at most once a day and every dashboard page shows a warning.

### Comments

`Comments::ProcessInbound` acts only on questions and buying signals (`Comments::ReplyPlanner`), using fixed templates and no AI. It sends the commenter a DM (`Comments::PrivateReply`) and a short public reply pointing to it. If Meta refuses the DM, the public reply asks them to DM instead. Turn DMs off with `comment_private_replies: false` in the messaging policy.

Meta allows one DM per comment, within 7 days, and nothing more until the person answers.

### Handoffs

The bot stops replying to a conversation when:

- the customer asks for a person, or has given everything the team needs (the team is emailed)
- an admin activates a handoff
- someone on the team replies by hand from Instagram (no email)

It resumes `cool_off_period_hours` after the last human reply (default 4, set in the business content profile), or when an admin resolves the handoff. `Instagram::ResetExpiredHandoffsJob` checks every 10 minutes, scheduled by sidekiq-cron in `config/schedule.yml`.

If the customer wrote during the pause and nobody answered, the bot answers when it resumes and the team is emailed. The same email goes out if a customer asked for a person and nobody replied. Meta blocks replies more than 24 hours after the customer's last message.

Instagram's own automated replies (such as instant or away messages) look the same as a human reply, so turn them off or they will pause the bot.

### Dry run

Set `default_send_mode` to `dry_run` in the active messaging policy, or `INSTAGRAM_SEND_REPLIES=false` when no policy is active. DMs are saved as drafts and comment replies are recorded as skipped. Nothing is sent to Instagram.

## Security and privacy

- All pages need the admin login except the webhook, login, first-time setup, legal pages and Meta's data deletion callback.
- Meta access tokens are encrypted in the database with keys derived from `secret_key_base`. If that changes, reconnect Instagram.
- `POST /meta/data_deletion` verifies Meta's signature and records the request. If it matches the connection, the account is disconnected and its tokens are erased. The admin is emailed, and conversation history is left for them to review.

## Meta app setup

The app uses Meta's [Unified Login](https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-unified-login/get-started), so no Facebook Page is needed. An app that only serves your own Instagram account does not need App Review. Meta's webhook docs do say that `comments` notifications need Advanced Access, so test those with a real comment.

1. The Meta app must be owned by a business portfolio and use Facebook Login for Business.
2. On the app's Instagram webhook object, set the callback URL to `/webhooks/meta/instagram` and select `messages`, `messaging_postbacks`, `message_reactions` and `comments`. Publish the app, or Meta sends no webhooks.
3. Open Instagram > API setup with Unified login and create a configuration with `instagram_basic`, `instagram_manage_messages` and `instagram_manage_comments`. Choose a token that does not expire, if offered.
4. Add your Instagram account there, accept the invite on Instagram, generate a token and paste it in Instagram Settings. Connecting also subscribes the account to the webhooks.

To sign in with a button instead of pasting a token, set the configuration's redirect URL to `META_REDIRECT_URI` and put its ID in `META_LOGIN_CONFIG_ID`.

A connection made with the old Facebook Login keeps working until you reconnect. `facebook_page_id` and `page_access_token` exist only for that, and can be dropped afterwards.

## Environment variables

Required:

- Meta: `META_APP_SECRET`, `META_WEBHOOK_VERIFY_TOKEN`, and for the sign-in button `META_APP_ID`, `META_LOGIN_CONFIG_ID`, `META_REDIRECT_URI`
- AI: `GROQ_API_KEY`, `GEMINI_API_KEY` (embeddings)
- Public pages: `PUBLIC_CONTACT_EMAIL` (contact address on the privacy, terms and data deletion pages)
- Email: `SMTP_ADDRESS`, `SMTP_DOMAIN`, `SMTP_USERNAME`, `SMTP_PASSWORD`
- Production: `APP_HOST`, `APP_DOMAIN` (Caddy), `IG_SCHEDULER_DATABASE_PASSWORD`, and `RAILS_MASTER_KEY` or `SECRET_KEY_BASE`
- `start_ig_scheduler.sh` only: `NGROK_AUTHTOKEN`

Optional, with defaults:

- `META_WEBHOOK_APP_SECRET` (extra secret accepted for webhook signatures)
- `META_GRAPH_BASE` (`https://graph.facebook.com`), `GRAPH_API_VERSION` (`v27.0`)
- `GROQ_BASE_URL` (`https://api.groq.com/openai`), `GROQ_MODEL` (`openai/gpt-oss-120b`), `GROQ_VISION_MODEL` (`qwen/qwen3.8-27b`), `GROQ_MAX_TOKENS` (`2000`, includes the model's reasoning), `AI_TEMPERATURE` (`0.2`)
- `GEMINI_EMBEDDING_MODEL` (`gemini-embedding-001`), `AI_EMBEDDING_DIMENSIONS` (`768`)
- `INSTAGRAM_SEND_REPLIES` (`true`), `INSTAGRAM_AI_EVENT_COALESCE_SECONDS` (`0.5`)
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

Then open `/setup/new` to create the admin login, and connect Instagram from Instagram Settings.

## Tests

Needs Postgres with the pgvector extension, and Redis.

```bash
bin/rails test
```

CI runs the same suite on every pull request and push to `main`.

## Deploy

`docker-compose.prod.yml` runs Caddy, the web app, Sidekiq, Postgres and Redis, configured by `.env.production`. Migrations are not run automatically:

```bash
docker compose -f docker-compose.prod.yml up -d --build
docker compose -f docker-compose.prod.yml exec web bin/rails db:migrate
```

`config/deploy.yml` (Kamal) is an unused template.
