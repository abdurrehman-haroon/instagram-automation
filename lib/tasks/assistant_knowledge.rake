namespace :assistant do
  desc "Reindex knowledge chunks for a single Instagram account. Usage: rake assistant:reindex_account[ACCOUNT_ID]"
  task :reindex_account, [:account_id] => :environment do |_, args|
    account_id = args[:account_id].presence
    account = account_id ? InstagramAccount.find(account_id) : InstagramAccount.singleton
    Assistant::KnowledgeIndexer.new(account: account).call
    puts "Reindexed knowledge chunks for InstagramAccount ##{account.id}"
  end

  desc "Reindex knowledge chunks for all Instagram accounts"
  task reindex_all_accounts: :environment do
    Assistant::KnowledgeIndexer.reindex_all!
    puts "Reindexed knowledge chunks for all Instagram accounts"
  end
end
