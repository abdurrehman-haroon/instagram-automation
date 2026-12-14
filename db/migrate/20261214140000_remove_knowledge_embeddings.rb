# The AI now reads Business Content directly, so the searchable copy of it is no longer needed.
class RemoveKnowledgeEmbeddings < ActiveRecord::Migration[8.1]
  def up
    drop_table :instagram_account_knowledge_chunks
    disable_extension "vector"
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
