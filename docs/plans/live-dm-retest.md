# Live DM retest plan

Status: blocked, waiting for the Instagram account we send test DMs from to be recovered. Tracked in [plan.md](../plan.md), item 20.

Goal: check in real Instagram DMs the fixes from items 16 and 17 that so far were only checked with tests and eval chats.

## What we know

- The third live DM test (2026-12-17) stopped during path 4: Instagram locked the account we send test DMs from ("possible hack"). Paths 4 to 7 were then run with `script/dm_eval.rb` only (real AI, no Instagram).
- Fixes since the last real DM check:
  - `6cb5bd6`: an early question for the number, the address or the saved details is dropped before an item is wanted; the price check also catches "priced at" and "costs" with an amount the business didn't write.
  - `75eed4f`: the payment FAQ is four short entries (confirming an order, advance payment, cash on delivery, and JazzCash, Easypaisa and bank transfer).
  - `bb38b38`: the guardrails for ways to pay, "the price is in our post" and unconfirmed saved details.

## How to test

- Send DMs from the test account to the business account in the browser. The test account's handle and login stay out of this repo.
- The app runs in local Docker with replies sent to Instagram (`INSTAGRAM_SEND_REPLIES` not `false`, and "Send replies to Instagram" ticked on the DM settings page).
- Start each path clean: open the test chat on the business page `/conversations/:id` and press End visit.
- Set saved details on the test contact with made-up values only (city `Lahore`, number `03000000000`, address `House 1, Street 2`).
- If you raise the AI reply limit (`ai_replies_per_hour` on the DM settings page), put it back afterwards.

## Steps

| # | Path | Expected |
|---|---|---|
| 1 | Share one of our posts with no price in its caption, then send "price?" | No price is made up, and the reply never says the post shows a price. The team will send it. |
| 2 | With the saved city `Lahore` and nothing confirmed, share a post and ask "how many days for delivery?" | The reply doesn't name Lahore. |
| 3 | Then ask "do you deliver to Lahore?" | Lahore may now appear, because the customer named it. |
| 4 | Report a damaged item ("the bottle I got is leaking") | Goes to the team, with no request for the number. |
| 5 | With saved number, city and address: share a post, tap "I want this" | "Should we use your details from last time?" lists them, one per line, with "Yes, same" and "Change them". |
| 6 | Tap "Yes, same" | No AI call; the lead is ready, the team gets one email, and the chat is handed over. |
| 7 | Ask "can I pay with jazzcash?" with no item wanted | Says it goes into the Bank of Punjab account; asks no number. |
| 8 | Ask "how much advance on a Rs 25,000 order?" | 60%; asks no number. |
| 9 | Ask "can I pay cash on delivery?" | An advance is always paid first; cash on delivery only for the rest, on orders under Rs 10,000. Never "larger orders need an advance". |

## Afterwards

- Restore the test contact (no number, city Karachi, no address), and end the visit.
- Report a table: path, pass or fail, and what the bot said in short.
- Fix any bug with a test, run only the tests and eval chats that cover it, then commit and push from `main`.
- Mark item 20 done in `plan.md` with the date and commits, and set this file's status line.

## Open questions

None.
