# Code practice

Write boring, obvious code that a person can read top to bottom. Read this before writing or reviewing code.

When two rules pull apart, prefer in this order: correctness, readability, consistency with this codebase, simplicity, performance.

## Readability

- Choose the version that takes the least effort to understand, not the shortest or cleverest one.
- Keep the main flow visible. The primary method of a controller, job or service should tell the story of what happens.
- Use domain names (`conversation`, `contact`, `reply_text`), not `data`, `result`, `obj` or `tmp`.
- Return early instead of nesting.
- Comments explain why: business rules, Meta's limits, workarounds. They don't repeat the code.

## Methods and abstractions

- Extract a method only when it is reused, names a real domain step, isolates real complexity or makes testing easier. Don't split a clear 20-line method into one-line helpers.
- No new layers, base classes, concerns, factories or generic wrappers for needs that don't exist yet.
- Not everything needs a service object. Use one when there is a real operation with its own dependencies.
- Avoid metaprogramming, dynamic dispatch and callbacks that hide behaviour.
- No `utils` or `helpers` dumping grounds. Keep behaviour next to its domain.

## This app

- Services live under `app/services/<domain>/` (`dms`, `comments`, `handoffs`, `workflow`). Follow the pattern of the files nearby.
- Controllers and jobs stay thin, but not so thin that the flow is hidden.
- Anything sent to a customer goes through the existing sending classes (`Dms::Sender`, `Comments::Sender`), so dry run applies and every DM is recorded.
- Don't let the AI promise what the business content doesn't say. Enforce it in code, not only in the prompt.
- Jobs that talk to Meta or an AI provider use `RetriesThenAlerts`. Don't retry a send that may already have arrived.

## Data

- PostgreSQL is the source of truth. Redis holds queues and short-lived state.
- Use constraints for data integrity. No business rules in triggers.
- Use a transaction only when several writes must succeed or fail together.
- Never edit a migration that has been applied; add a new one. Think about existing rows.
- Add an index only for a query that exists.

## Errors, logs and security

- Handle errors where something useful can be done. Don't rescue and hide them.
- Log what failed, with record IDs. Never log tokens, message text, phone numbers or names.
- Keep authentication, signature checks and tokens explicit and conventional. No custom crypto.

## Changes

- Read the nearby code first and match it.
- Change only what the task needs. No unrequested features, renames, reformatting or clean-up.
- Don't create a file for every small thing.
- If an assumption changes behaviour, say so.

## Tests

- Test behaviour, not private methods.
- Mock external services (Meta, the AI provider), not the database.
- Use made-up data only.

## Before showing a change

- Can someone follow it without an explanation?
- Is there a helper, layer or file that could be removed?
- Is every changed line needed for this task?
- Do `bin/rubocop` and the tests pass?
