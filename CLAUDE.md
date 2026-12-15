# CLAUDE.md

Rails 8.1 app that answers the DMs and comments of one Instagram Professional account. `README.md` explains how it works.

The app is in development and not released yet. Don't describe it as live or in production, and don't treat changes as going live.

## Never add personal or sensitive information

This repository is **public**. Anything committed here can be read by anyone and stays in the git history.

Business details are fine: the business name, prices, delivery times and charges, policies, FAQs and other business content.

Never put any of these in code, tests, seeds, docs, comments, commit messages, branch names or pull requests:

- Names, emails, phone numbers, addresses or usernames of real people, customers or team members
- Customer messages, photos, webhook payloads, logs, or database dumps or screenshots with customer data
- Tokens, API keys, passwords, `.env` files or tunnel URLs
- Local paths that include a computer username

Use made-up values such as `owner@example.com` and `03000000000`. If you find personal information or a secret, report it before changing or pushing anything.

## Business content seed

`db/seeds/instagram_account_business_content.rb` must match the business content in the database (profile, FAQs and policies). When business content changes, update the seed too. If the database has newer content than the seed, copy it into the seed. `db/seeds/dm_settings.rb` must match the DM settings saved in the dashboard in the same way.

Only business content and settings go in seeds, never conversations, contacts or messages.

## Working rules

- Before writing or reviewing code, read `docs/code-practice.md` and follow it.
- Work on `main` in the main checkout, not on side branches. Commit each finished, tested change as you go and push it from `main`.
- The Docker containers mount the main checkout, so edits there reach the running development app.
- Ask before running a migration that drops data.
- Research notes (DMs, posts, pricing, customer patterns) go in `~/Desktop/p/research/<business>/`, never in this repository. The rules are in `~/Desktop/p/research/README.md`.

## Commands

```bash
./start_ig_scheduler.sh   # build and run everything in Docker
bin/rubocop               # lint
```

Run the tests from the main checkout, in the running web container, on the test database and a spare Redis slot:

```bash
docker compose exec -e RAILS_ENV=test -e REDIS_URL=redis://redis:6379/15 web bin/rails test
```
