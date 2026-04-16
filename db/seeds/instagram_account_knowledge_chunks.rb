account = InstagramAccount.singleton
account.save! unless account.persisted?

Knowledge::Indexer.new(account: account).call
