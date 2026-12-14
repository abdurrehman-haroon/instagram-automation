account = InstagramAccount.singleton
account.save!(validate: false) unless account.persisted?

Knowledge::Indexer.new(account: account).call
