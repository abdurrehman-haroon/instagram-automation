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

ActiveRecord::Schema[8.0].define(version: 2026_04_05_154000) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "dispositions", force: :cascade do |t|
    t.bigint "status_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.integer "position", default: 0, null: false
    t.boolean "is_active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status_id", "position"], name: "index_dispositions_on_status_id_and_position"
    t.index ["status_id", "slug"], name: "index_dispositions_on_status_id_and_slug", unique: true
    t.index ["status_id"], name: "index_dispositions_on_status_id"
  end

  create_table "external_logs", force: :cascade do |t|
    t.string "loggable_type", null: false
    t.bigint "loggable_id", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["loggable_type", "loggable_id"], name: "index_external_logs_on_loggable", unique: true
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
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "external_log_id"
    t.index ["external_log_id"], name: "index_incoming_webhooks_on_external_log_id"
    t.index ["message_id"], name: "index_incoming_webhooks_on_message_id"
    t.index ["object_type", "entry_id"], name: "index_incoming_webhooks_on_object_type_and_entry_id"
    t.index ["received_at"], name: "index_incoming_webhooks_on_received_at"
    t.index ["source", "event_type"], name: "index_incoming_webhooks_on_source_and_event_type"
  end

  create_table "instagram_account_business_contents", force: :cascade do |t|
    t.bigint "instagram_account_id", null: false
    t.jsonb "profile", default: {}, null: false
    t.jsonb "faq_entries", default: [], null: false
    t.jsonb "policy_entries", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_account_id"], name: "idx_on_instagram_account_id_3cc835a303", unique: true
  end

  create_table "instagram_account_checkpoint_flows", force: :cascade do |t|
    t.bigint "instagram_account_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.boolean "is_active", default: false, null: false
    t.jsonb "definition", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_account_id", "is_active"], name: "idx_account_checkpoint_flows_active"
    t.index ["instagram_account_id", "slug"], name: "idx_account_checkpoint_flows_slug", unique: true
    t.index ["instagram_account_id"], name: "idx_on_instagram_account_id_81c6489137"
  end

# Could not dump table "instagram_account_knowledge_chunks" because of following StandardError
#   Unknown type 'vector(768)' for column 'embedding'


  create_table "instagram_accounts", force: :cascade do |t|
    t.string "ig_user_id"
    t.text "access_token"
    t.datetime "token_expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "facebook_page_id"
    t.text "page_access_token"
    t.string "email"
    t.index ["facebook_page_id"], name: "index_instagram_accounts_on_facebook_page_id"
  end

  create_table "instagram_contacts", force: :cascade do |t|
    t.string "ig_scoped_user_id", null: false
    t.string "username"
    t.string "name"
    t.string "profile_picture_url"
    t.datetime "last_seen_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "external_log_id"
    t.string "phone_number"
    t.string "city"
    t.index ["external_log_id"], name: "index_instagram_contacts_on_external_log_id"
    t.index ["ig_scoped_user_id"], name: "index_instagram_contacts_on_ig_scoped_user_id", unique: true
    t.index ["last_seen_at"], name: "index_instagram_contacts_on_last_seen_at"
  end

  create_table "instagram_conversations", force: :cascade do |t|
    t.bigint "instagram_contact_id", null: false
    t.string "platform_conversation_id"
    t.datetime "started_at"
    t.datetime "last_message_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "status_id", null: false
    t.bigint "disposition_id"
    t.bigint "external_log_id"
    t.boolean "handoff_active", default: false, null: false
    t.datetime "handoff_at"
    t.jsonb "handoff_summary", default: {}, null: false
    t.datetime "last_human_message_at"
    t.datetime "ai_batch_until"
    t.bigint "last_ai_processed_message_id"
    t.jsonb "sales_checkpoint_state", default: {}, null: false
    t.index ["ai_batch_until"], name: "index_instagram_conversations_on_ai_batch_until"
    t.index ["disposition_id"], name: "index_instagram_conversations_on_disposition_id"
    t.index ["external_log_id"], name: "index_instagram_conversations_on_external_log_id"
    t.index ["handoff_active"], name: "index_instagram_conversations_on_handoff_active"
    t.index ["instagram_contact_id"], name: "index_instagram_conversations_on_instagram_contact_id", unique: true
    t.index ["last_ai_processed_message_id"], name: "index_instagram_conversations_on_last_ai_processed_message_id"
    t.index ["last_message_at"], name: "index_instagram_conversations_on_last_message_at"
    t.index ["platform_conversation_id"], name: "index_instagram_conversations_on_platform_conversation_id"
    t.index ["status_id"], name: "index_instagram_conversations_on_status_id"
  end

  create_table "instagram_message_llm_metadata", force: :cascade do |t|
    t.bigint "instagram_message_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "external_log_id"
    t.index ["external_log_id"], name: "index_instagram_message_llm_metadata_on_external_log_id"
    t.index ["instagram_message_id"], name: "index_instagram_message_llm_metadata_on_instagram_message_id", unique: true
  end

  create_table "instagram_messages", force: :cascade do |t|
    t.bigint "instagram_contact_id", null: false
    t.bigint "instagram_conversation_id", null: false
    t.bigint "incoming_webhook_id"
    t.string "platform_message_id"
    t.string "direction", null: false
    t.datetime "sent_at"
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "role", null: false
    t.text "content"
    t.datetime "received_at"
    t.bigint "status_id", null: false
    t.bigint "disposition_id"
    t.bigint "external_log_id"
    t.string "in_reply_to_platform_message_id"
    t.index ["disposition_id"], name: "index_instagram_messages_on_disposition_id"
    t.index ["external_log_id"], name: "index_instagram_messages_on_external_log_id"
    t.index ["incoming_webhook_id"], name: "index_instagram_messages_on_incoming_webhook_id"
    t.index ["instagram_contact_id"], name: "index_instagram_messages_on_instagram_contact_id"
    t.index ["instagram_conversation_id", "role", "in_reply_to_platform_message_id"], name: "idx_instagram_messages_reply_link"
    t.index ["instagram_conversation_id", "sent_at"], name: "index_instagram_messages_on_conversation_and_sent_at"
    t.index ["instagram_conversation_id"], name: "index_instagram_messages_on_instagram_conversation_id"
    t.index ["platform_message_id"], name: "idx_instagram_messages_platform_id_unique", unique: true, where: "(platform_message_id IS NOT NULL)"
    t.index ["role"], name: "index_instagram_messages_on_role"
    t.index ["sent_at"], name: "index_instagram_messages_on_sent_at"
    t.index ["status_id"], name: "index_instagram_messages_on_status_id"
    t.check_constraint "direction::text = ANY (ARRAY['inbound'::character varying::text, 'outbound'::character varying::text])", name: "chk_instagram_messages_direction_enum"
    t.check_constraint "role::text = ANY (ARRAY['customer'::character varying::text, 'assistant'::character varying::text, 'human'::character varying::text, 'system'::character varying::text])", name: "chk_instagram_messages_role_enum"
  end

  create_table "status_transitions", force: :cascade do |t|
    t.string "statusable_type", null: false
    t.bigint "statusable_id", null: false
    t.bigint "from_status_id"
    t.bigint "to_status_id", null: false
    t.bigint "from_disposition_id"
    t.bigint "to_disposition_id"
    t.bigint "changed_by_id"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["changed_by_id"], name: "index_status_transitions_on_changed_by_id"
    t.index ["from_disposition_id"], name: "index_status_transitions_on_from_disposition_id"
    t.index ["from_status_id"], name: "index_status_transitions_on_from_status_id"
    t.index ["statusable_type", "statusable_id", "created_at"], name: "idx_status_transitions_statusable_created_at"
    t.index ["to_disposition_id"], name: "index_status_transitions_on_to_disposition_id"
    t.index ["to_status_id"], name: "index_status_transitions_on_to_status_id"
  end

  create_table "statuses", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.integer "position", default: 0, null: false
    t.boolean "requires_disposition", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "statusable_type", null: false
    t.index ["statusable_type", "position"], name: "index_statuses_on_statusable_type_and_position"
    t.index ["statusable_type", "slug"], name: "index_statuses_on_statusable_type_and_slug", unique: true
  end

  add_foreign_key "dispositions", "statuses"
  add_foreign_key "incoming_webhooks", "external_logs"
  add_foreign_key "instagram_account_business_contents", "instagram_accounts"
  add_foreign_key "instagram_account_checkpoint_flows", "instagram_accounts"
  add_foreign_key "instagram_account_knowledge_chunks", "instagram_accounts"
  add_foreign_key "instagram_contacts", "external_logs"
  add_foreign_key "instagram_conversations", "dispositions"
  add_foreign_key "instagram_conversations", "external_logs"
  add_foreign_key "instagram_conversations", "instagram_contacts"
  add_foreign_key "instagram_conversations", "statuses"
  add_foreign_key "instagram_message_llm_metadata", "external_logs"
  add_foreign_key "instagram_message_llm_metadata", "instagram_messages"
  add_foreign_key "instagram_messages", "dispositions"
  add_foreign_key "instagram_messages", "external_logs"
  add_foreign_key "instagram_messages", "incoming_webhooks"
  add_foreign_key "instagram_messages", "instagram_contacts"
  add_foreign_key "instagram_messages", "instagram_conversations"
  add_foreign_key "instagram_messages", "statuses"
  add_foreign_key "status_transitions", "dispositions", column: "from_disposition_id"
  add_foreign_key "status_transitions", "dispositions", column: "to_disposition_id"
  add_foreign_key "status_transitions", "statuses", column: "from_status_id"
  add_foreign_key "status_transitions", "statuses", column: "to_status_id"
end
