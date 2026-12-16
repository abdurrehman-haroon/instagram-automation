# DM flow: smarter, looser, cheaper

Status: Part A built (not merged). Parts B to D are proposals.

## Goals

1. Use as few tokens per DM as possible, because DMs will arrive in volume.
2. Make the bot smarter and less scripted, so it stops losing buyers.

**The rule:** the model understands and words the reply. Code decides what counts as a lead and what the bot may never say.

| The model is free to | Code still controls |
|---|---|
| Work out what the customer means, in any language | Phone numbers and links |
| Choose what to say and ask next | When the team is told, and when the bot pauses |
| Handle small talk and side questions | Price, stock, delivery time and authenticity claims |
| Word replies naturally | Dry run, send policy and Meta's 24-hour window |

## Where we are today

One reply sends about **4,300 input tokens** (estimated at 4 characters per token, measured with a made-up question):

| Part | Tokens | What happens to it |
|---|---|---|
| Business content | 1,800 | Keep, remove duplicates, move to the start so it can be cached |
| Instructions for all goals, sent every time | 700 | Remove |
| Output format description | 450 | Remove, use a strict JSON schema |
| Rules (partly repeated) | 700 | Merge |
| State, plan and history | 600 | Shrink |

Target: **about 2,000 tokens**, mostly cacheable.

### Check this before launch

Groq's [rate limit page](https://console.groq.com/docs/rate-limits) lists 8,000 tokens per minute and 200,000 per day as base limits for `openai/gpt-oss-120b`. If your account has those limits, today's prompt allows about **one reply a minute and 40 a day**. Your real limits are at `console.groq.com/settings/limits`.

Price is small by comparison: at $0.33 per million input tokens and $0.71 per million output tokens, 1,000 replies cost under $2 today.

## Part A: the model understands, and no lead is missed (steps 1 and 2)

### First

- Record input, output and cached tokens for every reply.
- Write about 30 made-up chats with the expected outcome of each. We need them to judge a looser bot, so this part of step 7 comes first.

### One call per turn

Before the call, code extracts phone numbers, links and tapped buttons, so the model sees what is already known.

The call returns a strict schema ([supported](https://console.groq.com/docs/structured-outputs) on the current model):

```
reply_text
language
product_reference      string or null
wants_to_buy           yes, no, unclear
refused                none, phone, city, purchase
wants_human            boolean
inappropriate          boolean
city, size             string or null
image_description      string or null
```

After the call, code updates the conversation from these facts, runs the guardrails and sends.

### Prompt layout

```
system  rules, then business content        same for every customer
user    what we know and what is missing    changes every turn
        last 6 messages, shortened
        latest message
```

Identical text at the start is [cached by Groq](https://console.groq.com/docs/prompt-caching): half price, and it doesn't count toward rate limits.

### What gets removed

The keyword lists in `Workflow::IntentClassifier` and most of `Workflow::StateResolver`.

### Lead levels

| Level | When | What happens |
|---|---|---|
| Interested | Product known and wants to buy | Listed on Leads, team told, bot keeps going |
| Contactable | Phone number known | Team emailed, bot keeps going |
| Ready | Product, phone and city, or asks for a person | Team emailed, bot pauses (as today) |

Each level is announced once, straight away: after the turn commits, `Instagram::LeadAlertJob` emails the team. A ready lead is announced by the handoff email instead. The level is stored in `instagram_conversations.lead_level`.

### Saving calls and tokens

- Answer split messages in one reply without a timer (`Dms::ProcessAiTurn`):
  - One worker answers a conversation at a time. It claims it with `instagram_conversations.ai_turn_claimed_until`, which runs out after 3 minutes in case the worker dies. A message's job that finds the conversation claimed leaves its message to that worker.
  - The worker shows "typing..." and calls the AI straight away, without locking the conversation, so new messages are saved meanwhile.
  - Before sending, it locks the conversation and looks for newer messages. If there are any, it drops the draft and answers them all together, up to 3 times; then it sends.
  - A message that points at an item not yet sent ("how much is this?" before the photo), or a bare "hi", waits before the AI is called, until the next message arrives or `photo_wait_seconds` after it (`Messaging::Batching::ReplyHold`). Instagram delivers a caption 4 to 7 seconds before its photo, so an AI call on the caption alone would be thrown away. There is no wait when the customer sent an item in the last 10 minutes, since "this" can mean that one.
- Skip the model for messages that are only an emoji or a thank you.
- Cap AI replies per customer (20 an hour), then pass the chat to the team.
- Lower the output limit from 2,000 to 800 tokens.
- On a rate limit, try again after the time Groq gives instead of emailing the team.
- Compare `openai/gpt-oss-20b`, about half the price, on the 30 chats. Switch only if it does as well.

## Part B: don't nag, follow up once (steps 3 and 4)

Status: built, not merged.

**Asking**

- Ask for each detail at most twice, and never again after a refusal. Code counts, and tells the model what it may still ask.
- After a refusal, carry on helping in the chat.
- Answer an inappropriate message once, politely. A second one in a row gets no reply; the next normal message does.
- The model reports what each reply asks for (`asked`), and code keeps the counts in the conversation state.

**Follow-up**

- When the bot replies, it books one check for that chat. If the customer has answered by then, nothing is sent.

  | Customer went quiet after | Follow up in |
  |---|---|
  | Being asked for phone or city | 2 hours |
  | Sharing a product | 4 hours |
  | Only general questions, or a refusal | Never |

- Nothing is sent from 22:00 to 10:00, or after Meta's 24-hour window.
- Not sent after a refusal or during a handoff.
- Fixed text per language, so it costs no tokens.
- Uses `instagram_conversations.follow_up_sent_at`, added in Part A. A new customer message clears it, so each silence can get one follow-up.
- `Instagram::FollowUpJob` is booked after the reply commits, and checks everything again before sending.
- If the AI provider asks to wait more than 5 minutes (a daily limit), the team is emailed instead.

## Model fallback

Status: built, not merged.

- `dm_settings.ai_models` lists the models in order, each as `provider:model`: `gpt-oss-120b` and `gpt-oss-20b` on DeepInfra (paid per token), then the same two on Groq's free tier. Both support strict JSON output.
- When a model is rate-limited, out of credit (401, 402, 403) or down (5xx, timeout), it is skipped for as long as the provider says, or a minute (kept in Redis), and the next one answers.
- Only when every model is limited does the job wait, or email the team if the wait is over 5 minutes.
- On the same 30 chats, `gpt-oss-20b` passed 27 and missed two clear buyers, so it is the backup, not the default.

## Voice notes

Status: built, not merged.

- Before the turn, each new voice note is downloaded (Instagram's link expires) and sent to the voice models in order: `Qwen3-ASR-1.7B` and `whisper-large-v3` on DeepInfra, then `whisper-large-v3-turbo` on Groq. On a test voice note Qwen3-ASR heard "Lahore" where Groq's Whisper heard "the heart".
- The text is saved in `instagram_messages.voice_transcript`, and the outcome under `payload["voice_note"]`: transcribed, failed, too_large or disabled.
- From then on it counts as what the customer typed: phone and city are read from it, it is shown to the model as "customer (voice note): ...", and it is never treated as a thank-you.
- If it cannot be heard, the model is told so and asks the customer to type it. Transcription never fails the turn.
- Whisper writes numbers with commas or dashes ("0300, 1234567"), so phone numbers may now be split by those too.

## Part C: buttons and real answers (steps 5 and 6)

Status: buttons built, not merged. Real answers are content work in the dashboard.

**Buttons** are rows in `dm_quick_replies`, edited on the dashboard's Buttons page. Code decides when they show; the rows decide what they say and do.

| Moment | Shows when |
|---|---|
| `product_shared` | This message shared a post or link, the customer hasn't said they want it, and the reply asks nothing else |
| `ask_city` | The reply asks for the city, the city isn't known and they haven't refused it |

No buttons during a handoff, after an abusive message, on follow-ups, or when `dm_settings.quick_replies_enabled` is off. At most 13, labels up to 20 characters, in the customer's language.

| Action | A tap |
|---|---|
| `wants_item` | Marks a buyer and asks for whatever is still missing (product, phone, city), never something refused or asked twice |
| `has_question` | "Sure, what would you like to know?" |
| `set_city` | Saves the button's value as the city; with product and phone the lead is ready |
| `ask_ai` | The AI answers the label as if it were typed |

Taps other than `ask_ai` need no AI call, and are answered even when the hourly AI reply limit is reached. Instagram returns `btn:<id>`; a deleted or switched-off button is treated as typed text. A new moment is one rule in `Dms::QuickReplyPicker`; a new action is one branch in `Dms::QuickReplyAction`. Default buttons come from `db/seeds/dm_quick_replies.rb`, which only adds missing ones.

**Real answers:** fill in delivery charges, timing, payment and returns under Knowledge in the dashboard. Keep each answer short, since all of it is sent to the model. None of it goes in the repo.

## Part D: measure (step 7)

A dashboard view of chats → product → phone → city → handoff, with tokens per reply.

## Order and safety

Build A, B, C, D, one at a time, each reviewed before the next. Try each in dry run on the sample chats before it goes live.

## Settings

All of these live in the single `dm_settings` row, edited on the DM settings page and created by `db/seeds/dm_settings.rb`:

| Setting | Default |
|---|---|
| `photo_wait_seconds` | 8 |
| `ai_replies_per_hour` | 20 |
| `follow_up_enabled` | true |
| `follow_up_after_ask_minutes`, `follow_up_after_product_minutes` | 120, 240 |
| `quiet_hours_start`, `quiet_hours_end` | 22, 10 |
| `time_zone` | Asia/Karachi |
| `ai_models` | deepinfra: gpt-oss-120b, gpt-oss-20b; groq: gpt-oss-120b, gpt-oss-20b |
| `voice_notes_enabled` | true |
| `voice_models` | deepinfra: Qwen3-ASR-1.7B, whisper-large-v3; groq: whisper-large-v3-turbo |
| `vision_models` | deepinfra: Qwen3-VL-30B-A3B-Instruct; groq: qwen3.8-27b |
| `voice_note_max_megabytes` | 3 |
| `quick_replies_enabled` | true |
| `send_replies`, `comment_private_replies` | true, true |
| `max_context_messages` | 6 |
| `assistant_rules` | none |
| `other_page_username` | blank (off) |
| `other_page_topics` | furniture words in English and Roman Urdu |
