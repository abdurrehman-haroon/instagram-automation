require "langchain"

# langchainrb logs every AI request with its headers, the API key included.
# A logger of its own at warn level keeps those lines out and still shows errors.
Langchain.logger = ActiveSupport::Logger.new($stdout, level: :warn) if Langchain.respond_to?(:logger=)
