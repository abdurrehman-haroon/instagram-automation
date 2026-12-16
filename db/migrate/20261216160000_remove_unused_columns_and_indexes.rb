# Webhooks with a bad signature are rejected before they are saved, so signature_valid was always true.
# The old Facebook Login connection is gone: every account connects with Unified Login.
# The comment indexes served no query (the dashboard searches those columns with ILIKE, which they can't help).
class RemoveUnusedColumnsAndIndexes < ActiveRecord::Migration[8.1]
  COMMENT_INDEXES = %i[commenter_username handoff_email_sent_at media_id platform_comment_id skip_reason].freeze

  def change
    remove_column :incoming_webhooks, :signature_valid, :boolean, default: true, null: false
    remove_index :instagram_accounts, :facebook_page_id
    remove_column :instagram_accounts, :facebook_page_id, :string
    remove_column :instagram_accounts, :page_access_token, :text
    COMMENT_INDEXES.each { |column| remove_index :instagram_comments, column }
  end
end
