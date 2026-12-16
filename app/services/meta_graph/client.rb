require "json"

module MetaGraph
  class Client
    include HTTParty

    base_uri "#{ENV.fetch("META_GRAPH_BASE", "https://graph.facebook.com").delete_suffix("/")}/#{ENV.fetch("GRAPH_API_VERSION", "v27.0")}"

    def initialize(access_token:)
      @access_token = access_token
    end

    def get(path, query: {})
      execute(:get, path, query: query)
    end

    def post(path, body: {}, query: {})
      execute(:post, path, body: body, query: query)
    end

    def post_json(path, body: {}, query: {})
      execute(:post, path, json_body: body, query: query)
    end

    private

    attr_reader :access_token

    def execute(method, path, query: {}, body: {}, json_body: nil)
      options = {}
      merged_query = (query || {}).merge(access_token: access_token).compact
      options[:query] = merged_query if merged_query.present?

      if json_body.present?
        options[:headers] = { "Content-Type" => "application/json" }
        options[:body] = JSON.generate(json_body)
      elsif body.present?
        options[:body] = body
      end

      path = "/#{path}" unless path.to_s.start_with?("/")
      response = method == :get ? self.class.get(path, options) : self.class.post(path, options)
      handle_response!(response)
    rescue Net::OpenTimeout, SocketError, Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::ENETUNREACH => e
      # Never reached Meta.
      raise MetaGraph::TransientError, e.message
    rescue HTTParty::Error, Timeout::Error, Errno::ECONNRESET => e
      # A post may have gone through before the connection dropped, and retrying could message the customer twice.
      raise MetaGraph::TransientError, e.message if method == :get

      raise MetaGraph::Error, e.message
    end

    def handle_response!(response)
      return response.parsed_response if response.success?

      body = response.parsed_response
      code = body.dig("error", "code") if body.is_a?(Hash) && body["error"].is_a?(Hash)
      error_class = MetaGraph::TransientError::CODES.include?(code) ? MetaGraph::TransientError : MetaGraph::Error
      raise error_class.new(response_message(response), code: code)
    end

    def response_message(response)
      body = response.parsed_response
      return response.message unless body.is_a?(Hash)

      body.dig("error", "message") || body.to_s
    end
  end
end
