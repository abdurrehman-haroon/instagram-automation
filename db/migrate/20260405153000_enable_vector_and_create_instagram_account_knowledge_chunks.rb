class EnableVectorAndCreateInstagramAccountKnowledgeChunks < ActiveRecord::Migration[8.0]
  EMBEDDING_DIMENSIONS = 768

  def up
    enable_vector_extension!

    create_table :instagram_account_knowledge_chunks do |t|
      t.references :instagram_account, null: false, foreign_key: true
      t.string :source_kind, null: false
      t.string :source_key, null: false
      t.string :title, null: false
      t.text :content, null: false
      t.jsonb :metadata, null: false, default: {}
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    execute <<~SQL
      ALTER TABLE instagram_account_knowledge_chunks
      ADD COLUMN embedding vector(#{EMBEDDING_DIMENSIONS}) NOT NULL
    SQL

    add_index :instagram_account_knowledge_chunks,
      [ :instagram_account_id, :source_kind, :source_key ],
      unique: true,
      name: "idx_account_knowledge_chunks_source"
    add_index :instagram_account_knowledge_chunks,
      [ :instagram_account_id, :source_kind, :position ],
      name: "idx_account_knowledge_chunks_lookup"
  end

  def down
    drop_table :instagram_account_knowledge_chunks
    disable_extension "vector" if extension_enabled?("vector")
  end

  private

  def enable_vector_extension!
    enable_extension "vector"
  rescue ActiveRecord::StatementInvalid => e
    raise ActiveRecord::StatementInvalid, <<~MESSAGE.squish
      PGVector extension 'vector' is not available in this Postgres installation.
      Install the pgvector extension on the database server, then rerun db:migrate.
      Original error: #{e.message}
    MESSAGE
  end
end
