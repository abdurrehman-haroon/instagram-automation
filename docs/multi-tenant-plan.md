# Multi-tenant plan

Goal: one app serving several Instagram Professional accounts, each belonging to an **organization**, with its own login, business content, policies, conversations and leads.

## What Meta allows

- One Meta app can serve several Instagram accounts. Accounts that have a role on the app work with Standard Access, so two of our own accounts need no App Review.
- Each account has its own token, rate limits and 24-hour reply window.
- All accounts' webhooks go to the same callback URL. Each `entry` carries the Instagram account ID (`entry[].id`), which is how we find the organization.
- Serving accounts we don't own needs Advanced Access, App Review and usually Business Verification.

## Approach

Use the `acts_as_tenant` gem with an `Organization` model:

- `Organization` (name, slug, `is_active`). `Organization.current` returns `ActsAsTenant.current_tenant`.
- Every tenant table gets `organization_id` and `acts_as_tenant :organization`, so queries are scoped automatically and a missing tenant cannot leak another organization's data.
- Requests set the tenant from the signed-in admin. Webhooks set it from the Instagram account ID. Jobs take an organization ID and run inside `ActsAsTenant.with_tenant(organization)`.

## Data model

| Table | Change |
|---|---|
| `organizations` | New |
| `admins` | New: `organization_id`, `email`, `password_digest`. Login moves off `instagram_accounts` |
| `instagram_accounts` | Add `organization_id`, unique `ig_user_id`. One account per organization for now |
| `instagram_account_business_contents` | Add `organization_id` |
| `instagram_contacts`, `instagram_conversations`, `instagram_messages`, `instagram_message_llm_metadata`, `instagram_comments` | Add `organization_id` |
| `incoming_webhooks`, `external_logs`, `data_deletion_requests` | Add `organization_id`, nullable: an event may arrive before we know the account |
| `dm_settings`, `dm_quick_replies` | Add `organization_id`; `dm_settings` becomes one row per organization instead of the single row with id 1 |
| `statuses`, `dispositions`, `status_transitions` | Shared workflow, stays global unless an organization needs its own |

Unique indexes on Instagram IDs (contact, conversation, message, comment) become scoped by `organization_id`.

## Migration of existing data

1. Create the tables and nullable `organization_id` columns.
2. Create the first organization and assign every existing row to it. Copy the current login into `admins`.
3. Make `organization_id` `NOT NULL` with foreign keys, and update the unique indexes.

No data is dropped.

## Code changes

1. **Remove `InstagramAccount.singleton`** (about 25 call sites). Services take `account:` explicitly or use `Organization.current.instagram_account`.
2. **Webhook:** for each `entry`, find the `InstagramAccount` by `entry["id"]`, then set the tenant and store the webhook with its `organization_id`. Unknown IDs are stored without an organization and logged.
3. **Jobs:** `ProcessIncomingMessageJob` and the others take the organization ID. The cron jobs (`ResetExpiredHandoffsJob`, `CheckConnectionJob`) loop over active organizations.
4. **Auth:** `Admin` with `has_secure_password`; the session stores `admin_id`; `ApplicationController` sets the tenant from `current_admin.organization`. First-time setup creates an organization, its admin and its account.
5. **Connecting Instagram:** `Meta::ConnectAccount` connects to the current organization's account and refuses an `ig_user_id` already used by another organization. The data deletion callback finds the account by its ID.
6. **Alerts and email:** handoff and alert emails go to the organization's own address.
7. **Seeds:** one business content seed per organization, `db/seeds/organizations/<slug>.rb`, kept in sync with the database as CLAUDE.md requires.

## Tests

- A tenant-isolation test per model: records from organization A are invisible while B is the tenant.
- Webhook routing: events for two accounts land in the right organizations.
- Jobs run with the tenant they were given.
- Existing tests run against a default organization set up in `test_helper`.

## Before this: connect the real account

The local app is connected to a test Instagram account, not to faradini.pakistan. Until the real account is connected, customers' DMs don't reach the bot, and prices can't be read from Faradini's posts (the app reads captions only for its own account's posts).

- Add faradini.pakistan to the Meta app's Instagram API setup, accept the invite on Instagram, and connect it in Instagram Settings (README, steps 3 and 4).
- Check that webhooks arrive for it and that `Instagram::OwnPostDetails` reads a real caption.
- Keep `INSTAGRAM_SEND_REPLIES=false` at first and read the drafted replies before switching sending on.

## Order of work

1. Organization, admins and `organization_id` columns, with the data migration.
2. `acts_as_tenant` on the models and the tenant set in requests and jobs.
3. Webhook routing by account ID.
4. Remove `singleton`, update auth and setup.
5. Seeds per organization.
6. Connect the second Instagram account under a second organization and test in dry run.
