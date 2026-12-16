# Code

How this repo is built and how we write code in it. Read this before writing or reviewing code. `README.md` explains how the app works.

## Stack

| Part | What we use |
|---|---|
| Language and framework | Ruby 3.3.4, Rails 8.1 |
| Database | PostgreSQL 15, schema in `db/structure.sql` (not `schema.rb`) |
| Jobs | Sidekiq on Redis. Scheduled jobs use sidekiq-cron (`config/schedule.yml`) |
| Front end | Server-rendered ERB, Turbo, Stimulus, importmap and Tailwind. No Node build |
| HTTP | Faraday and HTTParty. Meta calls go through `MetaGraph::Client` |
| AI | OpenAI-compatible APIs (DeepInfra first, Groq as the fallback) through `ruby-openai` and `langchainrb`. Models are listed in DM settings as `provider:model` |
| Auth | One admin login with `bcrypt`. Meta tokens are encrypted in the database |
| Tests | Minitest with fixtures and `minitest-mock` |
| Lint | `rubocop-rails-omakase` (`bin/rubocop`) and `brakeman` |
| Running locally | Docker Compose (`./start_ig_scheduler.sh`): web, Sidekiq, Postgres, Redis and ngrok |

Don't add a gem when Rails or a few lines of plain Ruby will do.

## Layout

```
app/controllers/   thin controllers, one per dashboard page; webhooks under instagram/ and meta/
app/jobs/instagram/  Sidekiq jobs; RetriesThenAlerts in jobs/concerns
app/models/        Active Record models, with data rules and small queries
app/services/<domain>/  the work, grouped by domain:
  ai/              AI calls: reply composer, output schema, voice notes, model limits
  dms/             inbound DMs, the AI turn, sending, buttons, fixed replies
  comments/        comment replies and private replies
  handoffs/        pausing the bot and telling the team
  workflow/        lead state, fact checks, reply guardrails
  custom_orders/   UK link and screenshot prices
  meta/, meta_graph/  Meta connection, signatures and the Graph API client
  leads/, knowledge/, messaging/, instagram/, alerts/
db/seeds/          business content and settings only
script/dm_eval.rb  plays the made-up chats in test/dm_chats.yml against the real AI
```

Each service is a plain Ruby class under `app/services/<domain>/`, namespaced by its folder (`Dms::Sender`). Follow the pattern of the files next to it.

## Principles

Write boring, obvious code that someone can read from top to bottom.

When two rules conflict, choose in this order: correctness, readability, consistency with this codebase, simplicity, performance.

### Readability

- Choose the version that is easiest to understand, not the shortest or cleverest.
- Keep the main flow visible. The main method of a controller, job or service should tell the story of what happens.
- Use domain names (`conversation`, `contact`, `reply_text`), not `data`, `result`, `obj` or `tmp`.
- Return early instead of nesting.
- Comments explain why: business rules, Meta's limits and workarounds. They don't repeat the code.

### Methods and abstractions

- Extract a method only when it is reused, names a real domain step, isolates real complexity or makes testing easier. Don't split a clear 20-line method into one-line helpers.
- Don't add layers, base classes, concerns, factories or generic wrappers for needs that don't exist yet.
- Not everything needs a service object. Use one for a real operation with its own dependencies.
- Avoid metaprogramming, dynamic dispatch and callbacks that hide behaviour.
- No `utils` or `helpers` dumping grounds. Keep behaviour next to its domain.

## Rules for this app

- **Sending:** everything sent to a customer goes through `Dms::Sender` or `Comments::Sender`, so dry run applies and every DM is recorded.
- **The AI words the reply, code decides.** The model reads the customer and writes the reply. Code decides leads, handoffs and what the bot may never say. Don't let the AI promise anything the business content doesn't say: enforce it in code (`Workflow::ReplyGuardrails`, `Workflow::FactsCheck`), not only in the prompt.
- **AI output** uses a strict JSON schema (`Ai::OutputValidator`). Keep the prompt short, because it goes with every reply. Put text that doesn't change at the start, so it can be cached.
- **Fixed replies need no AI call.** Button taps, requests for a person, other-page redirects and order-status replies use fixed text.
- **Jobs** that call Meta or an AI provider include `RetriesThenAlerts`. Never retry a send that may already have arrived.
- **Settings** live in the single `dm_settings` row and its dashboard page. Don't add environment variables for things an admin should change.
- **Controllers and jobs** stay thin, but not so thin that the flow is hidden.

## Data

- PostgreSQL is the source of truth. Redis holds queues and short-lived state only.
- Use database constraints for data integrity. Don't put business rules in triggers.
- Use a transaction only when several writes must succeed or fail together.
- Never edit a migration that has run. Add a new one, and think about existing rows.
- Ask before running a migration that drops data.
- Add an index only for a query that exists.
- Seeds hold business content and settings only, never conversations, contacts or messages. Keep them in sync with the database (see `CLAUDE.md`).

## Errors, logs and security

- Handle an error where something useful can be done. Don't rescue it just to hide it.
- Log what failed, with record IDs. Never log tokens, message text, phone numbers or names.
- Keep authentication, signature checks and tokens explicit and conventional. No custom crypto.
- The repo is public: no personal data or secrets anywhere (see `CLAUDE.md`).

## Tests

- Test behaviour, not private methods.
- Mock external services (Meta and the AI providers), not the database. Tests never open real pages or call Instagram: `test_helper.rb` stubs post captions and link pages.
- Use made-up data only.
- Run only the tests for the files you changed, plus rubocop on them, from the running web container:

  ```bash
  docker compose exec -e RAILS_ENV=test -e REDIS_URL=redis://redis:6379/15 web bin/rails test test/services/dms/sender_test.rb
  ```

- When a change affects replies, run only the eval chats it touches. These use real AI quota:

  ```bash
  docker compose exec -e RAILS_ENV=test -e REDIS_URL=redis://redis:6379/15 -e INSTAGRAM_SEND_REPLIES=false web bin/rails runner script/dm_eval.rb "chat name" "another chat"
  ```

- Run the full suite or the full eval only when asked.

## Making a change

- Read the nearby code first and match it.
- Change only what the task needs: no unrequested features, renames, reformatting or cleanup.
- Don't create a file for every small thing.
- If an assumption changes behaviour, say so.
- Update `README.md` when behaviour changes, and `docs/plan.md` when planned work starts, ends or changes.

### Before committing

- Can someone follow it without an explanation?
- Is there a helper, layer or file that could be removed?
- Is every changed line needed for this task?
- Do rubocop and the relevant tests pass?
- Is there any personal data or secret in the diff?

Commit messages are one short line in the imperative that says what changed for the app, for example "Send every DM through one Dms::Sender".
