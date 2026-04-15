module Config
  class KnowledgeChunksController < ApplicationController
    before_action :set_account

    def index
      @knowledge_chunks = @account.knowledge_chunks.ordered
    end

    def rebuild
      Assistant::KnowledgeIndexer.new(account: @account).call
      redirect_to config_knowledge_chunks_path, notice: "Knowledge chunks rebuilt from current business content."
    end

    private

    def set_account
      @account = InstagramAccount.singleton
      @account.save! unless @account.persisted?
    end
  end
end
