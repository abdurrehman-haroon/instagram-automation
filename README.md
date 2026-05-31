# Instagram DM Assistant (Single Account)

Rails 8 app for a single Instagram Professional account that:

- Connects account via Meta OAuth
- Receives Instagram webhooks
- Persists inbound/outbound messages and raw payloads
- Runs async DM reply flow with Sidekiq
- Uses LangChain + Ollama (local network) to generate short structured replies
- Tracks conversation/message workflow with Status + Disposition + Transition history

## Current Architecture

Inbound flow:

1. Meta sends webhook to `POST /webhooks/meta/instagram`
2. Payload stored in `incoming_webhooks` (+ `external_logs`)
3. `Instagram::ProcessIncomingMessageJob` enqueued
4. Job records/updates contact, conversation, message
5. `Assistant::InstagramSalesAssistant` builds recent conversation context
6. Assistant uses business context tools backed by `config/business/*.yml`
7. LangChain calls Ollama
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
- `META_WEBHOOK_APP_SECRET`
- `META_REDIRECT_URI`
- `META_WEBHOOK_VERIFY_TOKEN`

Graph:

- `META_GRAPH_BASE` (default: `https://graph.facebook.com`)
- `GRAPH_API_VERSION` (default: `v25.0`)

Messaging:

- `INSTAGRAM_SEND_REPLIES` (`true`/`false`)
- `FACEBOOK_PAGE_ID` (optional page selection hint)

AI:

- `GROQ_API_KEY`
- `GROQ_BASE_URL` (default: `https://api.groq.com/openai`)
- `GROQ_MODEL`
- `GROQ_MAX_TOKENS` (default: `700`)
- `AI_TEMPERATURE` (default: `0.2`)
- `GEMINI_API_KEY` (embeddings only)
- `GEMINI_EMBEDDING_MODEL` (default: `gemini-embedding-001`)
- `AI_EMBEDDING_DIMENSIONS` (default: `768`)

Business content:

- `config/business/profile.yml`
- `config/business/faq.yml`
- `config/business/policies.yml`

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
