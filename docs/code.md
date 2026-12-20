# Code

How this repo is built and how we write code in it. Read this before writing or reviewing code. `README.md` explains how the app works.

## Stack

| Part | What we use |
|---|---|
| Language and framework | Ruby 3.3.4, Rails 8.1 |
| Database | PostgreSQL 15, schema in `db/structure.sql` (not `schema.rb`). In production, Solid Cache and Solid Cable use their own databases, loaded from `db/cache_schema.rb` and `db/cable_schema.rb` (`schema_format: ruby` in `config/database.yml`) |
| Jobs | Sidekiq on Redis. Scheduled jobs use sidekiq-cron (`config/schedule.yml`) |
| Front end | Server-rendered ERB, Turbo, Stimulus, importmap and Tailwind. No Node build. Styles are Tailwind only: `app/assets/tailwind/application.css` holds the `ui-*` classes, and Puma rebuilds it while developing. Use `button_class`, `badge_class` and the `shared/ui` partials rather than new CSS classes |
| HTTP | Faraday and HTTParty. Meta calls go through `MetaGraph::Client` |
| AI | OpenAI-compatible APIs (DeepInfra first, Groq as the fallback) through `ruby-openai` and `langchainrb`. Models are listed in DM settings as `provider:model` |
| Auth | `users` with `bcrypt` and a role: `admin` or the business's `owner` login. Meta tokens are encrypted in the database |
| Tests | Minitest with fixtures and `minitest-mock` |
| Lint | `rubocop-rails-omakase` (`bin/rubocop`) and `brakeman` |
| Running locally | Docker Compose (`./start_ig_scheduler.sh`): web, Sidekiq, Postgres, Redis and ngrok |

Don't add a gem when Rails or a few lines of plain Ruby will do.

## Layout

```
app/controllers/   thin controllers, one per page:
  admin/           everything, for admins (Admin::BaseController checks the role)
  consumer/        the business's own pages, at the top level of the URL
  instagram/, meta/, oauth/  webhooks and the Meta connection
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

Write boring, obvious Rails code. Optimize for the least mental effort to understand it, not the fewest lines. Ask: would this be pleasant to review in a pull request?

When choices conflict, pick in this order: correct, readable, idiomatic Rails and consistent with this codebase, least complexity and abstraction, easy to maintain, fast. Put performance first only for a real performance problem.

### Readability

- Choose the version that is easiest to understand, not the shortest or cleverest. Slightly longer and straightforward beats a clever one-liner.
- Keep the main flow visible. Someone should understand a service, job or controller mainly by reading `call` or its main public method, top to bottom.
- Use domain names (`conversation`, `contact`, `reply_text`, `link_prices`), not `data`, `result`, `res`, `obj`, `item`, `tmp`, `val`, `payload` or `response`, unless the meaning is obvious from the line.
- Break long chains into intermediate variables with names:

  ```ruby
  # Not this
  users.select(&:active?).map(&:orders).flatten.compact.group_by(&:status).transform_values(&:count)

  # This
  active_users = users.select(&:active?)
  orders = active_users.flat_map(&:orders).compact
  orders.group_by(&:status).transform_values(&:count)
  ```

- Split complicated conditions into separate guard clauses or named conditions:

  ```ruby
  # Not this
  return unless user&.active? && !user.admin? && (order.paid? || order.credit?) && !order.cancelled?

  # This
  return unless user&.active?
  return if user.admin?
  return if order.cancelled?
  return unless order.paid? || order.credit?
  ```

- Use guard clauses for invalid or exceptional cases. Use a normal `if/else` when it shows the business choice more clearly. Don't fragment a method into a row of early returns.
- Avoid Ruby tricks a mid-level Rails developer would have to stop and decode: complicated `tap`, nested `then`, `public_send`, clever splats, piled-up `&.`, unusual enumerable combinations. If you use syntax that isn't obvious, it must be clearly the simplest option; otherwise rewrite it.
- Make business rules explicit where they are decided, not hidden in callbacks, generic helpers or dense expressions:

  ```ruby
  raise RefundAmountExceeded if refund_amount > order.remaining_refundable_amount
  ```

- Comments explain why: business rules, Meta's limits, workarounds and anything intentionally unusual. They don't repeat the code (`# Find the user`).

### Methods and abstractions

- Extract a method only when it is reused, names a real domain step, isolates real complexity, or clearly makes the main method easier to read. Extract by responsibility, not line count: a clear 15–25 line method beats a 5-line method that calls six tiny helpers.
- Don't create private methods that are called once and hold 1–3 trivial lines, only wrap another call, or only rename something obvious. They make the reader jump around the file.

  ```ruby
  # Not this
  def call
    user = find_user
    update_user(user)
  end

  private

  def find_user
    User.find(params[:id])
  end

  def update_user(user)
    user.update!(name: params[:name])
  end

  # This
  def call
    user = User.find(params[:id])
    user.update!(name: params[:name])
  end
  ```

- Don't add service objects, concerns, decorators, strategies, builders, factories, wrappers, modules or base classes without a concrete reason today. Solve the current problem first (YAGNI).
- Not everything needs a service object. Use one for a real operation with its own dependencies.
- Use Rails naturally: `order.update!(status: :completed)`, not a wrapper around it. Let the database do filtering it can express clearly, but don't write unreadable query chains just to save a query.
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

- Read the nearby code first and match its naming, service pattern, error handling, transactions and tests. Don't bring in a new architecture because you prefer it.
- Change only what the task needs, and keep existing behaviour unless asked: no unrequested features, renames, reformatting, refactoring of unrelated code or moving code between files. Keep diffs small and reviewable.
- Don't create a file for every small thing.
- If an assumption changes behaviour, say so.
- Update `README.md` when behaviour changes, and `docs/plan.md` when planned work starts, ends or changes.

### Before committing

Review the code for readability first, and simplify it if any answer is wrong:

- Can a Rails developer follow the flow immediately, without an explanation?
- Is the main business flow visible in the main method?
- Is there a method used once that should stay inline, or a helper, layer or file that could be removed?
- Is any Ruby cleverer than it needs to be?
- Are the names about the domain?
- Does it look like idiomatic Rails, not framework-free enterprise code?
- Could it be simpler?
- Is every changed line needed for this task?
- Do rubocop and the relevant tests pass?
- Is there any personal data or secret in the diff?

Commit messages are one short line in the imperative that says what changed for the app, for example "Send every DM through one Dms::Sender".
