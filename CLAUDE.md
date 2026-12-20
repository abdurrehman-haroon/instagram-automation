# CLAUDE.md

A Rails 8.1 app that answers the DMs and comments of one Instagram Professional account.

These are the shared instructions for everyone who works on this repo, people and Claude sessions on any account. Put a rule that should apply to everyone here or in `docs/`, not in personal memory.

## Docs

| File | What it holds | Read it |
|---|---|---|
| `CLAUDE.md` | Rules for working in this repo | Always |
| `README.md` | How the app works, setup, environment variables | Before changing behaviour |
| `docs/code.md` | Stack, layout, coding rules, tests | Before writing or reviewing code |
| `docs/plan.md` | Agreed work: open, in progress and done, with resolutions | Before planning or starting a feature |
| `docs/plans/` | Detailed plans for bigger work, linked from `plan.md` | Before working on that item |

### Keeping the docs current

Updating the docs is part of every change. Do it yourself, without being asked, in the same commit as the code:

- **Behaviour changed** (a reply, a flow, a setting, a job, an environment variable): update `README.md`.
- **We agreed to do something** ("we will do this", "let's do X later"): add it to `docs/plan.md` as open. If it needs real design, write `docs/plans/<name>.md` from the template in `docs/plans/README.md` and link it.
- **Work started or finished:** move its `plan.md` entry, and when it's finished, write the resolution with the date and commit. Update its detailed plan's status line too.
- **A coding rule, the stack or the layout changed:** update `docs/code.md`.
- **A working rule changed:** update this file.

Before each commit, check that every doc this change touches still matches the code. If an earlier commit left a doc stale, fix it as well. Don't create other doc files outside this list.

Write plainly: short sentences, headings, lists and tables, with code names in backticks.

## Status

The app runs in production for faradini.pakistan at `https://dmdealer.xyz`, on one server with `docker-compose.prod.yml` (README, Production setup). Local Docker is for development and uses a separate test Instagram account and Meta app.

Server access, URLs, Meta app IDs, env file locations and deploy steps are in `~/Desktop/p/ops/instagram-automation.md`. It is private and outside this repository: read it before working on either environment, update it when the setup changes, and never copy its contents here.

A change reaches production only when it is pushed and then deployed on the server. Don't deploy, restart production or change its database unless the user asks.

## Never add personal or sensitive information

This repository is **public**. Anything committed here can be read by anyone and stays in the git history.

Business details are fine: the business name and its Instagram handles, prices, delivery times and charges, policies, FAQs and other business content.

Never put any of these in code, tests, seeds, docs, comments, commit messages, branch names or pull requests:

- Names, emails, phone numbers, addresses or usernames of real people, customers or team members
- Customer messages, photos, webhook payloads, logs, or database dumps or screenshots with customer data
- Tokens, API keys, passwords, `.env` files or tunnel URLs
- Local paths that include a computer username

Use made-up values such as `owner@example.com` and `03000000000`. If you find personal information or a secret, report it before changing or pushing anything.

## Seeds

- `db/seeds/instagram_account_business_content.rb` must match the business content in the database (profile, FAQs and policies). When business content changes, update the seed too. If the database is newer than the seed, copy its content into the seed.
- `db/seeds/dm_settings.rb` must match the DM settings saved on the dashboard in the same way.
- `db/seeds/dm_quick_replies.rb` must match the quick reply buttons saved on the dashboard in the same way.
- Every profile and setting the team edits on the dashboard belongs in a seed. Login details and the Instagram connection (tokens) never do.
- Seeds hold business content and settings only, never conversations, contacts or messages.

## Working rules

- Work on `main` in the main checkout. Don't use worktrees or side branches. The Docker containers mount the main checkout, so edits there reach the running development app.
- Commit each finished, tested change, then push it from `main`. Commit only your own files: another session may have uncommitted work in the same checkout.
- Before each commit, check the diff for personal data and secrets.
- Run only the tests and eval chats that cover your change (commands in `docs/code.md`). Run everything only when asked.
- Ask before running a migration that drops data.
- Research notes (DMs, posts, pricing, customer patterns) go in `~/Desktop/p/research/<business>/`, never in this repository. The rules are in `~/Desktop/p/research/README.md`.

## Commands

```bash
./start_ig_scheduler.sh   # build and run everything in Docker
bin/rubocop               # lint
```

Run tests in the running web container, on the test database and a spare Redis slot:

```bash
docker compose exec -e RAILS_ENV=test -e REDIS_URL=redis://redis:6379/15 web bin/rails test test/path/to/file_test.rb
```
