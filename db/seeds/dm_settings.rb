# The DM settings as saved in the dashboard. Keep this in step with the database: when a setting changes
# there, change it here too. Seeding sets every value below, overwriting what the dashboard holds.
DmSetting.current.update!(
  send_replies: true,
  comment_private_replies: true,

  reply_wait_short_seconds: 2,
  reply_wait_seconds: 4,
  reply_wait_long_seconds: 8,
  reply_wait_max_seconds: 15,

  # Models are "provider:model". DeepInfra goes first; Groq's free tier is the fallback.
  ai_models: [ "deepinfra:openai/gpt-oss-120b", "deepinfra:openai/gpt-oss-20b", "groq:openai/gpt-oss-120b", "groq:openai/gpt-oss-20b" ],
  vision_models: [ "deepinfra:Qwen/Qwen3-VL-30B-A3B-Instruct", "groq:qwen/qwen3.8-27b" ],
  ai_replies_per_hour: 20,
  max_context_messages: 6,
  assistant_rules: [],

  follow_up_enabled: true,
  follow_up_after_ask_minutes: 120,
  follow_up_after_product_minutes: 240,
  quiet_hours_start: 22,
  quiet_hours_end: 10,
  time_zone: "Asia/Karachi",

  voice_notes_enabled: true,
  voice_models: [ "deepinfra:Qwen/Qwen3-ASR-1.7B", "deepinfra:openai/whisper-large-v3", "groq:whisper-large-v3-turbo" ],
  voice_note_max_megabytes: 3,
  quick_replies_enabled: true,

  # Furniture questions are sent to the business's home and furniture page.
  other_page_username: "faradinihome",
  other_page_topics: [
    "furniture", "sofa", "bubble sofa", "sofa set", "dining table", "coffee table", "side table", "console table",
    "trolley", "trolly", "serving trolley", "bed", "wardrobe", "cabinet", "bookshelf", "home decor", "almari", "almirah",
    "kursi", "kursiyan", "mez", "dining", "dining set", "table", "chair", "stool", "ottoman", "mattress", "dresser",
    "shoe rack", "drawer"
  ]
)
