module Workflow
  class ProcessTurn
    Result = Workflow::TurnProcessor::Result

    def initialize(inbound_message:, account: InstagramAccount.singleton)
      @inbound_message = inbound_message
      @account = account
    end

    def call
      Workflow::TurnProcessor.new(
        inbound_message: inbound_message,
        account: account
      ).call
    end

    private

    attr_reader :account, :inbound_message
  end
end
