account = InstagramAccount.singleton
account.save! unless account.persisted?

Assistant::KnowledgeIndexer.new(account: account).call
