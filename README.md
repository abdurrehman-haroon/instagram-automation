# Personal Instagram Scheduler

Single-user Rails app for one Instagram Professional account. It currently supports:

- Meta OAuth connection for your Instagram Professional account
- Scheduled Instagram image publishing
- Daily metrics snapshots (`followers_count`, `media_count`)
- Instagram webhook ingestion
- Automatic DM reply flow for incoming Instagram messages
- Webhook log UI to inspect received payloads

## Stack

- Ruby on Rails 8
- PostgreSQL
- Redis
- Sidekiq
- HTTParty
- Cloudinary
- ngrok for local webhook/OAuth callbacks

## High-Level Flow

1. `./start_ig_scheduler.sh` starts Postgres, Redis, ngrok, Rails, and Sidekiq.
2. The script updates `.env` with the current ngrok callback URLs.
3. You connect Instagram via Meta OAuth.
4. The app stores or reads the Instagram access token and IG user ID.
5. You can:
   - schedule posts
   - publish immediately
   - fetch metrics
   - receive Instagram webhook events
   - auto-reply to DMs

## Current App Areas

### Dashboard

- Route: `/`
- Files:
  - `app/controllers/dashboard_controller.rb`
  - `app/views/dashboard/show.html.erb`

Shows:

- Instagram account connection state
- token expiry
- quick post form
- recent posts
- latest metrics
- link to incoming webhook log

### OAuth

- Routes:
  - `/oauth/meta/start`
  - `/oauth/meta/callback`
- File:
  - `app/controllers/oauth/meta_controller.rb`

Flow:

1. Generates a CSRF state token.
2. Redirects to Meta OAuth dialog.
3. Exchanges the returned code for a short-lived token.
4. Exchanges that for a long-lived token.
5. Resolves IG user id by trying:
   - `short_token.user_id` / `short_token.ig_user_id` (Instagram Login flow)
   - `GET /me?fields=id,username`
   - fallback: `GET /me/accounts` -> `GET /{page-id}?fields=instagram_business_account`
6. Stores:
   - `ig_user_id`
   - `access_token`
   - `token_expires_at`

Scopes currently requested:

- `instagram_business_basic`
- `instagram_business_manage_messages`
- `instagram_manage_comments`

You can override scopes with `META_OAUTH_SCOPES`.

### Post Scheduling / Publishing

- Routes:
  - `/posts`
  - `/posts/new`
  - `POST /posts`
  - `POST /posts/:id/publish_now`
- Files:
  - `app/controllers/posts_controller.rb`
  - `app/services/instagram/publisher.rb`
  - `app/jobs/instagram/publish_post_job.rb`

Flow:

1. User submits a post with:
   - `image_url`
   - or `image_file`
   - `caption`
   - `scheduled_at`
2. If a file is uploaded and Cloudinary is configured:
   - file is uploaded to Cloudinary
   - returned `secure_url` becomes `image_url`
3. The post is saved.
4. `Instagram::PublishPostJob` is enqueued immediately or at `scheduled_at`.
5. Publishing uses the Instagram Graph API:
   - `POST /{ig-user-id}/media`
   - `POST /{ig-user-id}/media_publish`

### Metrics

- Route: `/metrics`
- Files:
  - `app/controllers/metrics_controller.rb`
  - `app/jobs/instagram/fetch_daily_metrics_job.rb`
  - `lib/tasks/metrics.rake`

Flow:

1. Job calls:
   - `GET /{ig-user-id}?fields=followers_count,media_count`
2. One `DailyMetric` row is saved per day.
3. UI shows up to 120 days of history.

Manual enqueue:

```bash
bin/rails metrics:fetch
```

### Webhooks

- Routes:
  - `GET /webhooks/meta/instagram`
  - `POST /webhooks/meta/instagram`
- Files:
  - `app/controllers/instagram/webhook_controller.rb`
  - `app/jobs/instagram/process_incoming_message_job.rb`
  - `app/models/incoming_webhook.rb`
  - `app/controllers/incoming_webhooks_controller.rb`
  - `app/views/incoming_webhooks/index.html.erb`
  - `app/views/incoming_webhooks/show.html.erb`

Flow:

1. Meta verifies the webhook with:
   - `hub.mode`
   - `hub.verify_token`
   - `hub.challenge`
2. For incoming POST events:
   - request body is parsed
   - signature validity is checked
   - payload is saved to `incoming_webhooks`
3. If the event contains a DM message:
   - the app enqueues `Instagram::ProcessIncomingMessageJob`
   - job normalizes conversation/message state
   - deterministic intent routing runs
   - Ollama returns structured JSON reply data
   - escalation rules are applied
   - response is sent with guardrails

Webhook log UI:

- `/incoming_webhooks`

### Automatic DM Reply

- Files:
  - `app/jobs/instagram/process_incoming_message_job.rb`
  - `app/services/instagram/direct_messenger.rb`
  - `app/services/instagram/send_reply.rb`
  - `app/services/conversations/intent_router.rb`
  - `app/services/conversations/state_updater.rb`
  - `app/services/conversations/escalation_decider.rb`
  - `app/services/crm/create_or_update_lead.rb`
  - `app/services/llm/ollama_client.rb`
  - `app/services/llm/compose_reply.rb`
  - `app/services/llm/parse_structured_response.rb`

Current behavior:

- Incoming DM messages are processed asynchronously.
- Replies are short and sales-oriented with deterministic guardrails.
- High intent / explicit human requests trigger escalation and lead handoff payload.
- Lead/memory/conversation state is persisted per conversation.

Graph API call used:

- `POST /{ig-user-id}/messages`

The reply text is configurable with:

- `INSTAGRAM_DM_AUTO_REPLY_TEXT`

## Models

### `InstagramAccount`

File:

- `app/models/instagram_account.rb`

Purpose:

- Represents the single connected Instagram account.

Columns:

- `ig_user_id`
- `access_token`
- `token_expires_at`

Important behavior:

- `InstagramAccount.singleton`
  - returns the first row or initializes one

### `Post`

File:

- `app/models/post.rb`

Purpose:

- Stores scheduled/published Instagram image posts.

Columns:

- `image_url`
- `caption`
- `scheduled_at`
- `published_at`
- `publish_error`

### `DailyMetric`

File:

- `app/models/daily_metric.rb`

Purpose:

- Stores one daily metrics snapshot for the account.

Columns:

- `recorded_on`
- `followers_count`
- `media_count`
- `payload`

### `IncomingWebhook`

File:

- `app/models/incoming_webhook.rb`

Purpose:

- Stores received webhook payloads for inspection/debugging.

Columns:

- `source`
- `object_type`
- `event_type`
- `entry_id`
- `sender_id`
- `recipient_id`
- `message_id`
- `signature_valid`
- `received_at`
- `payload`

### `InstagramConversation`

Purpose:

- Normalized customer thread state per Instagram account/contact.

Important columns (sales assistant):

- `instagram_user_id`
- `instagram_thread_id`
- `page_account_id`
- `status`
- `lead_stage`
- `assigned_human_id`
- `escalation_requested_at`
- `rolling_summary`
- `handoff_payload`

### `InstagramMessage`

Purpose:

- Normalized inbound/outbound message record.

Important columns:

- `role`
- `source`
- `external_message_id`
- `content`
- `raw_payload`
- `sent_at`
- `received_at`
- `llm_metadata`

### `ConversationMemory`

Purpose:

- Structured lead/customer memory for conversation state.

### `BusinessContext`

Purpose:

- Page/business truth source used by assistant prompts and guardrails.

### `CrmLead`

Purpose:

- Escalation and handoff-friendly lead record per conversation.

## Services

### `MetaGraph::Client`

File:

- `app/services/meta_graph/client.rb`

Purpose:

- Shared wrapper around Meta Graph API requests.

Behavior:

- builds base URL from:
  - `META_GRAPH_BASE`
  - `GRAPH_API_VERSION`
- appends `access_token` to requests
- supports form POST and JSON POST
- raises `MetaGraph::Error` on API failure

### `Instagram::Publisher`

File:

- `app/services/instagram/publisher.rb`

Purpose:

- Publishes an Instagram image post using the two-step content publishing flow.

### `Instagram::DirectMessenger`

File:

- `app/services/instagram/direct_messenger.rb`

Purpose:

- Sends an Instagram direct message reply.

## Jobs

### `Instagram::PublishPostJob`

File:

- `app/jobs/instagram/publish_post_job.rb`

Purpose:

- Publishes a scheduled post.

Behavior:

- idempotent if `published_at` already exists
- stores `publish_error` on failure

### `Instagram::FetchDailyMetricsJob`

File:

- `app/jobs/instagram/fetch_daily_metrics_job.rb`

Purpose:

- fetches and saves a daily metrics snapshot

Queue:

- `metrics`

### `Instagram::ProcessIncomingMessageJob`

File:

- `app/jobs/instagram/process_incoming_message_job.rb`

Purpose:

- orchestrates the DM sales assistant pipeline:
  - normalize inbound message
  - intent routing
  - LLM compose/parse
  - escalation decision
  - lead update
  - outbound reply send

Queue:

- `default`

## Routes

Defined in:

- `config/routes.rb`

Current main routes:

- `/`
- `/oauth/meta/start`
- `/oauth/meta/callback`
- `/webhooks/meta/instagram`
- `/posts`
- `/metrics`
- `/incoming_webhooks`
- `/instagram_accounts`
- `/business_contexts`
- `/instagram_contacts`
- `/instagram_conversations`
- `/instagram_messages`
- `/sidekiq`

## Environment Variables

These are the important env vars currently used by the code.

### Meta / OAuth / Graph API

- `META_APP_ID`
- `META_APP_SECRET`
- `META_REDIRECT_URI`
- `GRAPH_API_VERSION`
- `META_GRAPH_BASE`

### Webhooks

- `META_WEBHOOK_VERIFY_TOKEN`
- `META_WEBHOOK_CALLBACK_URL`
- `META_ENFORCE_WEBHOOK_SIGNATURE`

### DM Auto Reply

- `INSTAGRAM_DM_AUTO_REPLY_TEXT`

### Ollama / LLM

- `OLLAMA_BASE_URL`
- `OLLAMA_MODEL`
- `OLLAMA_KEEP_ALIVE`
- `OLLAMA_NUM_PREDICT`
- `OLLAMA_TIMEOUT_SECONDS`

### Cloudinary

- `CLOUDINARY_CLOUD_NAME`
- `CLOUDINARY_API_KEY`
- `CLOUDINARY_API_SECRET`

### Local Database / Redis

- `POSTGRES_HOST`
- `POSTGRES_PORT`
- `POSTGRES_USER`
- `POSTGRES_PASSWORD`
- `POSTGRES_DB`
- `POSTGRES_TEST_DB`
- `REDIS_URL`

## Local Startup

Preferred local boot:

```bash
./start_ig_scheduler.sh
```

What the script does:

1. stops previous Rails / Sidekiq / ngrok processes
2. restarts Docker services
3. starts ngrok on port `3000`
4. updates `.env` callback URLs if ngrok changed
5. starts Rails
6. starts Sidekiq

If you prefer manual boot:

```bash
docker compose up -d
bin/rails db:create db:migrate
bin/rails s
bundle exec sidekiq
```

## Meta Dashboard Configuration

Use your current ngrok host for:

- OAuth Redirect URI:
  - `https://<ngrok-host>/oauth/meta/callback`
- Webhook Callback URL:
  - `https://<ngrok-host>/webhooks/meta/instagram`

Meta settings typically needed:

- `App Domains`
- `Instagram API (Instagram Login) > OAuth Redirect URI`
- `Webhooks > Instagram object > Callback URL`
- `Webhooks > Instagram object > Verify Token`
- permissions/features:
  - `instagram_business_basic`
  - `instagram_business_manage_messages`
  - `instagram_manage_comments`
- subscribe webhook fields:
  - `messages`
  - `comments`

If you change ngrok host, re-run the startup script and update Meta if the script tells you the URL changed.

## Webhook Signature Behavior

Local/dev behavior:

- `META_ENFORCE_WEBHOOK_SIGNATURE="false"` means incoming webhook POSTs are accepted even if signature validation fails.

Production behavior:

- webhook signatures should be enforced

Current code:

- if `META_ENFORCE_WEBHOOK_SIGNATURE` is set, it controls enforcement
- otherwise production enforces, local/dev does not

## Current Caveats

1. The app is single-user by design.
2. Token storage is via DB row updated by OAuth callback.
3. DM auto-reply depends on correct Meta permissions, webhook subscription, and app/tester setup.
4. Incoming webhook persistence requires the migration for `incoming_webhooks` to be applied.

## Setup Checklist

1. Install gems
```bash
bundle install
```

2. Start services
```bash
./start_ig_scheduler.sh
```

3. Run migrations
```bash
bin/rails db:create db:migrate
```

4. Connect Instagram
- open `/oauth/meta/start`

5. Verify webhook in Meta dashboard

6. Test:
- schedule a post
- fetch metrics
- send a DM from another account
- inspect `/incoming_webhooks`

## Troubleshooting

### OAuth redirect fails

- Check `META_REDIRECT_URI`
- Check Meta `Valid OAuth Redirect URIs`
- Check ngrok domain is whitelisted in Meta `App Domains`

### Webhooks verify but no real webhook arrives

- confirm Meta webhook is subscribed to `messages`
- confirm app/tester access if app is still in development mode
- confirm ngrok URL matches what Meta has saved

### Webhook gets `401`

- local `.env` should have:
```env
META_ENFORCE_WEBHOOK_SIGNATURE="false"
```

### Image publishing fails

- the image URL must be public and reachable by Meta
- Cloudinary upload is the easiest stable option

### No `instagram_business_account`

- your Facebook Page is not correctly linked to the Instagram Professional account

### Token expiry

- long-lived tokens still expire
- reconnect OAuth before expiry
