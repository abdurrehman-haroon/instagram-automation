# Cleanup plan

What can be removed or merged to make the app smaller, cheaper to run and easier to change. Found by checking every class, method, column, setting, gem and doc against what the code uses today.

Status: done on this branch, except sections 1 (business details stay, by decision) and 2 (Knowledge data, waiting on the product team).

## Goals

- One place for each setting.
- No code, columns or data that nothing reads.
- No business details in the public repo.
- Fewer tokens per AI reply.

## 1. Private details in the public repo (first)

The business name appears in `Dms::ProcessAiTurn::FIRST_AI_MESSAGE_DISCLAIMER`, the four handoff email templates, `db/seeds/instagram_account_business_content.rb`, and as an Instagram handle in two test files.

- Read the name from Knowledge (`profile.company_name`) in the disclaimer and emails.
- Replace the business content seed with made-up example content, like `script/dm_eval.rb` uses. The real content stays in the database.
- Use a made-up handle in the tests.

The name stays in git history; removing it from there needs a history rewrite, which is a separate decision.

## 2. Knowledge data (database, no code)

About 7,500 characters, roughly 1,900 tokens, sent with every reply.

- Remove the 7 policy entries. They repeat rules now built into the prompt and code (no invented facts, product first, no pressure, team follow-up). Saves about 550 tokens a reply.
- Rewrite the 10 FAQ entries as short facts once the product team answers the open questions (delivery time and charges, payment, returns, order steps, tracking).
- Clear the old `assistant_rules` in the active prompt profile.

## 3. Settings in one place

Settings live in four places: `dm_settings`, `messaging_policies` (versioned JSON, 4 keys), `prompt_profiles` (versioned JSON, 3 keys) and environment variables.

- Move `default_send_mode`, `record_llm_metadata`, `include_quick_reply_titles` and `comment_private_replies` from messaging policies, and `max_context_messages` and `assistant_rules` from prompt profiles, into `dm_settings`.
- Remove `fallback_reply_text`, which nothing reads.
- Keep `INSTAGRAM_SEND_REPLIES` as the one safety switch for dev and tests.
- Then drop the `messaging_policies` and `prompt_profiles` tables, their models, `Policy::Resolve`, their two dashboard pages and `db/seeds/runtime_policies.rb`, and add a DM settings page instead.

**Drops two tables: needs approval before the migration runs.**

## 4. Conversation state

`conversation_state` keeps keys and values nothing reads any more.

- Remove keys: `asked_details`, `faq_topics_asked`, `last_asked_detail`, `last_objective`, `last_plan_reason`, `uk_link_request_count`, `intake_path`, `customer_details.variation`.
- Remove values never set: stages `faq_only`, `answered_faq`, `needs_size_or_variation`; routing status `faq_resolved`; kinds `faq`, `unclear`; reference type `image_only`; intent `weak`.
- Simplify `ConversationStatePresenter`, which still falls back to keys from the old design (`intent`, `missing_fields`, `eligibility_summary`, `next_action` and others).

Old conversations keep the extra keys until they next change; normalising drops them. No migration.

## 5. Unused code

Methods nothing calls:

- `InstagramComment#business_echo?`
- `IncomingWebhook#dm?`
- `InstagramConversation#handoff?`, `#recent_messages_for_ai`
- `InstagramMessage#inbound_customer?`, `#outbound_assistant?`, `#provider_payload`
- `InstagramAccountBusinessContent#match_faq_entry`, `#match_policy_entry`
- `InstagramContact#timeline_events` (and its one test)
- `ApplicationController#render_success_response`
- `ApplicationHelper#json_preview`, `#safe_json_parse`

Also:

- The `CITY:` button prefix in `DetailExtractor`. Buttons now send `btn:<id>`.
- The empty `.codex` file.

## 6. Columns and gems

- Columns never written or read: `instagram_contacts.profile_picture_url`, `instagram_messages.read_at`. **Dropping them needs approval.**
- Gems not used: `jbuilder`, `json-schema` (Groq now enforces the reply format), `byebug` (the `debug` gem covers it).
- Rails defaults the app doesn't use, since jobs run on Sidekiq and deploys use Docker Compose: `solid_queue`, `solid_cable`, `kamal`, `thruster`, with `config/queue.yml`, `config/recurring.yml`, `config/cable.yml`, `config/deploy.yml`, `.kamal/`, `bin/jobs`, `bin/kamal`, `bin/thrust`. Check production caching before removing `solid_cache`.
- Docker: switch `pgvector/pgvector:pg15` to `postgres:15` in both compose files. The database no longer uses the vector extension.

## 7. Lint

178 offenses in 31 files, almost all spacing inside array brackets, which `rubocop -a` fixes safely. One commit, nothing else in it.

## Order

1. Private details (1), since the repo is public.
2. Unused code, state keys, gems, lint (4, 5, 6 without columns, 7). No data changes.
3. Settings in one place (3) and the two unused columns. Approval needed for the dropped tables and columns.
4. Knowledge data (2), with the product team's answers.

Run the tests and the 30 made-up chats after each step.
