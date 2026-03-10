# Instagram DM Assistant (Single Account)

Rails 8 app for a single Instagram Professional account that:

- Connects account via Meta OAuth
- Receives Instagram webhooks
- Persists inbound/outbound messages and raw payloads
- Runs async DM reply flow with Sidekiq
- Uses Ollama (local network) to generate short structured replies
- Tracks conversation/message workflow with Status + Disposition + Transition history

## Current Architecture

Inbound flow:

1. Meta sends webhook to `POST /webhooks/meta/instagram`
2. Payload stored in `incoming_webhooks` (+ `external_logs`)
3. `Instagram::ProcessIncomingMessageJob` enqueued
4. Job records/updates contact, conversation, message
5. LLM infers intent from recent conversation context
6. Prompt built from:
   - Business context ENV values
   - Conversation state
   - Last 10 messages
   - Incoming message
   - Router result
7. Ollama called via `Llm::OllamaClient`
8. Structured output parsed/validated
9. Reply guardrails applied
10. Reply sent via Graph API (`Instagram::SendReply` / `Instagram::DirectMessenger`)
11. Outbound message + LLM metadata persisted

## Data Model (active)

- `instagram_accounts` (singleton account tokens/ids)
- `instagram_contacts`
- `instagram_conversations`
- `instagram_messages`
- `incoming_webhooks`
- `statuses`
- `dispositions`
- `status_transitions`
- `instagram_message_llm_metadata`
- `external_logs` (polymorphic raw payload storage)

Removed from active flow:

- `conversation_memories`
- `crm_leads`
- post scheduling / metrics tables and features

## Required ENV

Core Meta:

- `META_APP_ID`
- `META_APP_SECRET`
- `META_REDIRECT_URI`
- `META_WEBHOOK_VERIFY_TOKEN`

Graph:

- `META_GRAPH_BASE` (default: `https://graph.facebook.com`)
- `GRAPH_API_VERSION` (default: `v19.0`)

Auth mode:

- `META_LOGIN_MODE` (`facebook_login` or `instagram_login`)
- `META_OAUTH_SCOPES` (optional override)

Messaging:

- `INSTAGRAM_SEND_REPLIES` (`true`/`false`)
- `INSTAGRAM_DM_AUTO_REPLY_TEXT` (fallback text)
- `META_PAGE_ACCESS_TOKEN` (optional fallback for messaging)
- `FACEBOOK_PAGE_ID` (optional page selection hint)

Webhook:

- `META_ENFORCE_WEBHOOK_SIGNATURE` (`true`/`false`, default production true)

Ollama:

- `OLLAMA_BASE_URL` (example: `http://192.168.56.1:11434`)
- `OLLAMA_MODEL` (example: `qwen2.5:0.5b`)
- `OLLAMA_KEEP_ALIVE` (default: `30m`)
- `OLLAMA_NUM_PREDICT` (default: `60`)
- `OLLAMA_TIMEOUT_SECONDS` (default: `25`)

Prompt business context (optional):

- `ASSISTANT_TONE`
- `ASSISTANT_COMPANY_NAME`
- `ASSISTANT_COMPANY_DESCRIPTION`
- `ASSISTANT_FAQ_JSON`
- `ASSISTANT_POLICY_CONTEXT`
- `ASSISTANT_ALLOWED_CLAIMS`
- `ASSISTANT_DISALLOWED_CLAIMS`

## Local Run

If using bundled startup script:

```bash
./start_ig_scheduler.sh
```

Manual run:

```bash
# infra
docker compose up -d

# app setup
bin/rails db:create db:migrate db:seed

# app
bin/rails s -p 3000

# worker
bundle exec sidekiq
```

## Main Routes

- `/` dashboard
- `/oauth/meta/start`
- `/oauth/meta/callback`
- `GET /webhooks/meta/instagram` (verify)
- `POST /webhooks/meta/instagram` (events)
- `/incoming_webhooks`
- `/instagram_accounts`
- `/instagram_contacts`
- `/instagram_conversations`
- `/instagram_messages`
- `/sidekiq`

## Internal API Response Standard

Internal app-facing API endpoints under `/api/*` return a normalized envelope:

Success:

```json
{
  "success": true,
  "message": "Success",
  "data": {},
  "meta": {}
}
```

Error:

```json
{
  "success": false,
  "message": "Validation failed",
  "errors": ["..."],
  "error_code": "VALIDATION_FAILED"
}
```

Implemented in:

- `app/controllers/application_controller.rb`

Example API controller:

- `app/controllers/api/instagram_contacts_controller.rb`

Example routes:

- `GET /api/instagram_contacts`
- `GET /api/instagram_contacts/:id`
- `POST /api/instagram_contacts`

## External API Boundary Rule

External integration contracts are intentionally not wrapped or reshaped.

- Meta webhook endpoints remain plain text as required:
  - `GET /webhooks/meta/instagram`
  - `POST /webhooks/meta/instagram`
- Graph API payloads in service clients (`MetaGraph::Client`, messaging/publish services) are preserved as-is.

## Quick Verification Checklist

1. Connect account from dashboard.
2. Confirm `instagram_accounts` has `ig_user_id`, `access_token`.
3. Send webhook test payload.
4. Confirm row in `incoming_webhooks`.
5. Confirm Sidekiq processed `Instagram::ProcessIncomingMessageJob`.
6. Confirm inbound/outbound rows in `instagram_messages`.
7. Confirm outbound `llm_metadata` exists in `instagram_message_llm_metadata`.

## Notes

- This app is intentionally single-account.
- Status/disposition transitions are enforced through `Workflow::StatusTransitionService`.
- Raw payloads are centralized in `external_logs` via polymorphic `loggable`.
