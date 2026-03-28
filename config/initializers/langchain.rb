require "langchain"

Langchain.logger = Rails.logger if Langchain.respond_to?(:logger=)
