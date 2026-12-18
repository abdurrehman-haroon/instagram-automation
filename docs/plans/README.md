# Detailed plans

A plan goes here when a piece of work needs real design before anyone builds it: a data model, several steps, choices or open questions. Small work only needs an entry in [`../plan.md`](../plan.md).

| Plan | Status |
|---|---|
| [multi-tenant.md](multi-tenant.md) | open |
| [custom-order-price.md](custom-order-price.md) | parts 1 to 3 done, part 4 blocked |
| [in-stock-products.md](in-stock-products.md) | blocked |
| [live-dm-retest.md](live-dm-retest.md) | blocked |

## Rules

- One file per piece of work, named in kebab case (`multi-tenant.md`).
- Every plan has an entry in `plan.md` that links to it. `plan.md` holds the status. The plan holds the detail.
- Keep a plan up to date while the work happens. When the work is finished, put a status line under the title, add the resolution to `plan.md`, and keep the file as a record.
- A plan taken from another app is fine, but check every table, class and file name against this repo first.
- Made-up data only, as everywhere in this repo (see `CLAUDE.md`).

## Template

```markdown
# <Name> plan

Status: open. Tracked in [plan.md](../plan.md), item N.

Goal: what changes for the business or the customer, in one or two sentences.

## What we know
Limits, Meta rules, how customers behave, what exists in the code today.

## Approach
The design: models, tables, services, jobs, settings.

## Steps
1. Each step can be built, tested and committed on its own.

## Tests
What proves it works.

## Open questions
- What only the team or the product owner can decide.
```
