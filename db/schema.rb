# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_03_10_173000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "business_contexts", force: :cascade do |t|
    t.bigint "instagram_account_id"
    t.string "page_account_id", null: false
    t.string "tone_of_voice", default: "concise,friendly,sales", null: false
    t.text "company_description"
    t.jsonb "faq", default: {}, null: false
    t.text "product_policy_context"
    t.jsonb "escalation_rules", default: {}, null: false
    t.text "business_hours"
    t.text "allowed_claims"
    t.text "disallowed_claims"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_business_contexts_on_active"
    t.index ["instagram_account_id"], name: "index_business_contexts_on_instagram_account_id"
    t.index ["page_account_id"], name: "index_business_contexts_on_page_account_id", unique: true
  end

  create_table "conversation_memories", force: :cascade do |t|
    t.bigint "instagram_conversation_id", null: false
    t.string "customer_name"
    t.string "product_of_interest"
    t.string "budget"
    t.string "location"
    t.boolean "financing_interest"
    t.string "timeline_to_buy"
    t.boolean "wants_human", default: false, null: false
    t.integer "intent_score", default: 0, null: false
    t.string "last_classification"
    t.text "objections"
    t.jsonb "extracted_facts", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_conversation_id"], name: "index_conversation_memories_on_instagram_conversation_id", unique: true
    t.index ["intent_score"], name: "index_conversation_memories_on_intent_score"
    t.index ["wants_human"], name: "index_conversation_memories_on_wants_human"
  end

  create_table "crm_leads", force: :cascade do |t|
    t.bigint "instagram_conversation_id", null: false
    t.string "lead_temperature", default: "unknown", null: false
    t.integer "intent_score", default: 0, null: false
    t.string "status", default: "open", null: false
    t.boolean "requested_handoff", default: false, null: false
    t.text "summary"
    t.jsonb "contact_fields", default: {}, null: false
    t.jsonb "unanswered_questions", default: [], null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_conversation_id"], name: "index_crm_leads_on_instagram_conversation_id", unique: true
    t.index ["lead_temperature"], name: "index_crm_leads_on_lead_temperature"
    t.index ["requested_handoff"], name: "index_crm_leads_on_requested_handoff"
    t.index ["status"], name: "index_crm_leads_on_status"
  end

  create_table "daily_metrics", force: :cascade do |t|
    t.date "recorded_on", null: false
    t.integer "followers_count"
    t.integer "media_count"
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["recorded_on"], name: "index_daily_metrics_on_recorded_on", unique: true
  end

  create_table "incoming_webhooks", force: :cascade do |t|
    t.string "source", null: false
    t.string "object_type"
    t.string "event_type"
    t.string "entry_id"
    t.string "sender_id"
    t.string "recipient_id"
    t.string "message_id"
    t.boolean "signature_valid", default: true, null: false
    t.datetime "received_at", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id"], name: "index_incoming_webhooks_on_message_id"
    t.index ["object_type", "entry_id"], name: "index_incoming_webhooks_on_object_type_and_entry_id"
    t.index ["received_at"], name: "index_incoming_webhooks_on_received_at"
    t.index ["source", "event_type"], name: "index_incoming_webhooks_on_source_and_event_type"
  end

  create_table "instagram_accounts", force: :cascade do |t|
    t.string "ig_user_id"
    t.text "access_token"
    t.datetime "token_expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "facebook_page_id"
    t.text "page_access_token"
    t.index ["facebook_page_id"], name: "index_instagram_accounts_on_facebook_page_id"
  end

  create_table "instagram_contacts", force: :cascade do |t|
    t.bigint "instagram_account_id", null: false
    t.string "ig_scoped_user_id", null: false
    t.string "username"
    t.string "name"
    t.string "profile_picture_url"
    t.datetime "last_seen_at"
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_account_id", "ig_scoped_user_id"], name: "index_instagram_contacts_on_account_and_igsid", unique: true
    t.index ["instagram_account_id"], name: "index_instagram_contacts_on_instagram_account_id"
    t.index ["last_seen_at"], name: "index_instagram_contacts_on_last_seen_at"
  end

  create_table "instagram_conversations", force: :cascade do |t|
    t.bigint "instagram_account_id", null: false
    t.bigint "instagram_contact_id", null: false
    t.string "platform_conversation_id"
    t.string "status", default: "active", null: false
    t.datetime "started_at"
    t.datetime "last_message_at"
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "instagram_user_id"
    t.string "instagram_thread_id"
    t.string "page_account_id"
    t.string "lead_stage", default: "unknown", null: false
    t.string "assigned_human_id"
    t.datetime "escalation_requested_at"
    t.text "rolling_summary"
    t.jsonb "handoff_payload", default: {}, null: false
    t.string "last_classification"
    t.index ["instagram_account_id", "instagram_contact_id"], name: "index_instagram_conversations_on_account_and_contact", unique: true
    t.index ["instagram_account_id"], name: "index_instagram_conversations_on_instagram_account_id"
    t.index ["instagram_contact_id"], name: "index_instagram_conversations_on_instagram_contact_id"
    t.index ["instagram_thread_id"], name: "index_instagram_conversations_on_instagram_thread_id"
    t.index ["instagram_user_id"], name: "index_instagram_conversations_on_instagram_user_id"
    t.index ["last_message_at"], name: "index_instagram_conversations_on_last_message_at"
    t.index ["lead_stage"], name: "index_instagram_conversations_on_lead_stage"
    t.index ["page_account_id"], name: "index_instagram_conversations_on_page_account_id"
    t.index ["platform_conversation_id"], name: "index_instagram_conversations_on_platform_conversation_id"
    t.index ["status"], name: "index_instagram_conversations_on_status"
  end

  create_table "instagram_messages", force: :cascade do |t|
    t.bigint "instagram_account_id", null: false
    t.bigint "instagram_contact_id", null: false
    t.bigint "instagram_conversation_id", null: false
    t.bigint "incoming_webhook_id"
    t.string "platform_message_id"
    t.string "direction", null: false
    t.string "event_type", default: "message", null: false
    t.string "message_type", default: "text", null: false
    t.text "text"
    t.string "status", default: "received", null: false
    t.datetime "sent_at"
    t.datetime "read_at"
    t.string "reply_to_platform_message_id"
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "role"
    t.string "source", default: "instagram", null: false
    t.string "external_message_id"
    t.text "content"
    t.jsonb "raw_payload", default: {}, null: false
    t.datetime "received_at"
    t.jsonb "llm_metadata", default: {}, null: false
    t.index ["event_type"], name: "index_instagram_messages_on_event_type"
    t.index ["external_message_id"], name: "index_instagram_messages_on_external_message_id"
    t.index ["incoming_webhook_id"], name: "index_instagram_messages_on_incoming_webhook_id"
    t.index ["instagram_account_id", "external_message_id"], name: "idx_instagram_messages_account_external_id", unique: true, where: "(external_message_id IS NOT NULL)"
    t.index ["instagram_account_id", "platform_message_id"], name: "index_instagram_messages_on_account_and_platform_id", unique: true, where: "(platform_message_id IS NOT NULL)"
    t.index ["instagram_account_id"], name: "index_instagram_messages_on_instagram_account_id"
    t.index ["instagram_contact_id"], name: "index_instagram_messages_on_instagram_contact_id"
    t.index ["instagram_conversation_id", "sent_at"], name: "index_instagram_messages_on_conversation_and_sent_at"
    t.index ["instagram_conversation_id"], name: "index_instagram_messages_on_instagram_conversation_id"
    t.index ["role"], name: "index_instagram_messages_on_role"
    t.index ["sent_at"], name: "index_instagram_messages_on_sent_at"
    t.index ["source"], name: "index_instagram_messages_on_source"
  end

  create_table "posts", force: :cascade do |t|
    t.string "image_url", null: false
    t.text "caption"
    t.datetime "scheduled_at", null: false
    t.datetime "published_at"
    t.text "publish_error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["published_at"], name: "index_posts_on_published_at"
    t.index ["scheduled_at"], name: "index_posts_on_scheduled_at"
  end

  add_foreign_key "business_contexts", "instagram_accounts"
  add_foreign_key "conversation_memories", "instagram_conversations"
  add_foreign_key "crm_leads", "instagram_conversations"
  add_foreign_key "instagram_contacts", "instagram_accounts"
  add_foreign_key "instagram_conversations", "instagram_accounts"
  add_foreign_key "instagram_conversations", "instagram_contacts"
  add_foreign_key "instagram_messages", "incoming_webhooks"
  add_foreign_key "instagram_messages", "instagram_accounts"
  add_foreign_key "instagram_messages", "instagram_contacts"
  add_foreign_key "instagram_messages", "instagram_conversations"
end
