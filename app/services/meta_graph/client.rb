require "json"

module MetaGraph
  class Error < StandardError; end

  class Client
    include HTTParty

    base_uri "#{ENV.fetch("META_GRAPH_BASE", "https://graph.facebook.com").delete_suffix("/")}/#{ENV.fetch("GRAPH_API_VERSION", "v19.0")}"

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

      response = self.class.send(method, normalize_path(path), options)
      handle_response!(response)
    rescue HTTParty::Error, Timeout::Error, Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNRESET, Errno::ECONNREFUSED, Errno::EHOSTUNREACH, Errno::ENETUNREACH => e
      raise MetaGraph::Error, e.message
    end

    def handle_response!(response)
      raise MetaGraph::Error, response_message(response) unless response.success?

      response.parsed_response
    end

    def response_message(response)
      body = response.parsed_response
      return response.message unless body.is_a?(Hash)

      body.dig("error", "message") || body.to_s
    end

    def normalize_path(path)
      path.to_s.start_with?("/") ? path : "/#{path}"
    end
  end
end
