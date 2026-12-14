# CLAUDE.md

Rails 8.1 app that answers the DMs and comments of one Instagram Professional account. `README.md` explains how it works.

The app is in development and not released yet. Don't describe it as live or in production, and don't treat changes as going live.

## Never add personal or private information

This repository is **public**, but the app is built for a **private entity**. Anything committed here can be read by anyone and stays in the git history.

Never put any of these in code, tests, seeds, docs, comments, commit messages, branch names or pull requests:

- Names, emails, phone numbers, addresses or usernames of real people, customers or team members
- The private entity's name, domain, social handles, prices, suppliers or internal business details
- Customer messages, photos, webhook payloads, logs, database dumps or screenshots with real data
- Tokens, API keys, passwords, `.env` files or tunnel URLs
- Local paths that include a computer username

Use made-up values such as `owner@example.com` and `03000000000`. Keep real business content in the database, edited from the dashboard.

Some existing files already contain business details. Do not copy them into new places. If you find personal information or a secret, report it before changing or pushing anything.

## Working rules

- Before writing or reviewing code, read `docs/code-practice.md` and follow it.
- Commit or push only when asked.
- The Docker containers mount the main checkout, so edits there reach the running development app.
- Ask before running a migration that drops data.

## Commands

```bash
./start_ig_scheduler.sh   # build and run everything in Docker
bin/rubocop               # lint
```

Run the tests from the main checkout, in the running web container, on the test database and a spare Redis slot:

```bash
docker compose exec -e RAILS_ENV=test -e REDIS_URL=redis://redis:6379/15 web bin/rails test
```
