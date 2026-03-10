require "securerandom"

module Oauth
  class MetaController < ApplicationController
    INSTAGRAM_LOGIN_SCOPES = %w[
      instagram_business_basic
      instagram_business_manage_messages
      instagram_manage_comments
    ].freeze

    FACEBOOK_LOGIN_SCOPES = %w[
      pages_show_list
      pages_read_engagement
      business_management
      instagram_basic
      instagram_manage_messages
      instagram_business_basic
      instagram_business_manage_messages
      instagram_manage_comments
    ].freeze

    def start
      ensure_oauth_env!
      state = SecureRandom.hex(10)
      session[:meta_oauth_state] = state
      redirect_to "#{oauth_authorize_url}?#{oauth_query(state).to_query}", allow_other_host: true
    end

    def callback
      if params[:state] != session.delete(:meta_oauth_state)
        redirect_to root_path, alert: "Invalid OAuth state" and return
      end

      if params[:error].present?
        redirect_to root_path, alert: params[:error_description] || params[:error] and return
      end

      short_token = exchange_short_lived_token(params[:code])
      long_token = exchange_long_lived_token(short_token.fetch(:access_token))

      client = MetaGraph::Client.new(access_token: long_token.fetch(:access_token))
      context = resolve_connection_context(client: client, short_token: short_token)
      ig_user_id = context[:ig_user_id]

      if ig_user_id.blank?
        redirect_to root_path, alert: "Could not resolve Instagram user id from OAuth token. Check app permissions and account linking." and return
      end

      account = InstagramAccount.singleton
      attrs = {
        ig_user_id: ig_user_id,
        access_token: long_token[:access_token],
        token_expires_at: Time.current + long_token[:expires_in].to_i.seconds
      }
      attrs[:facebook_page_id] = context[:page_id] if account.has_attribute?(:facebook_page_id) && context[:page_id].present?
      attrs[:page_access_token] = context[:page_access_token] if account.has_attribute?(:page_access_token) && context[:page_access_token].present?

      account.update!(attrs)

      redirect_to root_path, notice: "Instagram account connected"
    rescue StandardError => e
      redirect_to root_path, alert: e.message
    end

    private

    def ensure_oauth_env!
      missing = %w[META_APP_ID META_APP_SECRET META_REDIRECT_URI].reject { |key| ENV[key].present? }
      return if missing.empty?

      raise "Missing ENV vars: #{missing.join(', ')}"
    end

    def oauth_query(state)
      {
        client_id: ENV.fetch("META_APP_ID"),
        redirect_uri: ENV.fetch("META_REDIRECT_URI"),
        scope: oauth_scopes.join(","),
        response_type: "code",
        state: state
      }
    end

    def oauth_authorize_url
      return ENV.fetch("META_OAUTH_AUTHORIZE_URL") if ENV["META_OAUTH_AUTHORIZE_URL"].present?

      if instagram_login_mode?
        "https://www.instagram.com/oauth/authorize"
      else
        "https://www.facebook.com/#{graph_version}/dialog/oauth"
      end
    end

    def oauth_scopes
      raw_scopes = ENV["META_OAUTH_SCOPES"].to_s.split(/[,\s]+/).map(&:strip).reject(&:blank?)
      scopes = raw_scopes.any? ? raw_scopes : (instagram_login_mode? ? INSTAGRAM_LOGIN_SCOPES : FACEBOOK_LOGIN_SCOPES)

      normalize_scopes_for_mode(scopes)
    end

    def normalize_scopes_for_mode(scopes)
      return scopes.uniq if instagram_login_mode?

      scopes.map { |scope| facebook_scope_alias(scope) }.uniq
    end

    def facebook_scope_alias(scope)
      case scope
      when "instagram_business_basic"
        "instagram_basic"
      when "instagram_business_manage_messages"
        "instagram_manage_messages"
      else
        scope
      end
    end

    def exchange_short_lived_token(code)
      return exchange_instagram_short_lived_token(code) if instagram_login_mode?

      url = build_graph_url(graph_version, "oauth", "access_token")
      response = HTTParty.get(url, query: {
        client_id: ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        redirect_uri: ENV.fetch("META_REDIRECT_URI"),
        code: code
      })
      parse_response(response)
    end

    def exchange_instagram_short_lived_token(code)
      url = ENV.fetch("META_INSTAGRAM_TOKEN_URL", "https://api.instagram.com/oauth/access_token")
      response = HTTParty.post(url, body: {
        client_id: ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        grant_type: "authorization_code",
        redirect_uri: ENV.fetch("META_REDIRECT_URI"),
        code: code
      })
      parse_response(response)
    end

    def exchange_long_lived_token(short_lived_token)
      grant_type = ENV.fetch("META_LONG_LIVED_GRANT_TYPE", "fb_exchange_token")
      token_param_key = grant_type == "ig_exchange_token" ? :access_token : :fb_exchange_token
      url = ENV.fetch("META_LONG_LIVED_TOKEN_URL", build_graph_url("oauth", "access_token"))
      query = {
        grant_type: grant_type,
        client_id: ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        token_param_key => short_lived_token
      }

      response = HTTParty.get(url, query: query)
      parse_response(response)
    end

    def resolve_connection_context(client:, short_token:)
      context = lookup_instagram_context_via_pages(client)
      return context if context[:ig_user_id].present?

      {
        ig_user_id: short_token[:ig_user_id].presence ||
          short_token[:user_id].presence ||
          lookup_instagram_user_id_via_me(client)
      }
    end

    def lookup_instagram_user_id_via_me(client)
      %w[id,username user_id,username].each do |fields|
        response = client.get("/me", query: { fields: fields })
        ig_id = response["id"].presence || response["user_id"].presence
        return ig_id if ig_id.present?
      rescue StandardError
        next
      end

      nil
    end

    def lookup_instagram_context_via_pages(client)
      pages_response = client.get("/me/accounts")
      pages = prioritize_pages(Array(pages_response["data"]))

      pages.each do |page|
        result = client.get("/#{page['id']}", query: { fields: "instagram_business_account" })
        ig_id = result.dig("instagram_business_account", "id")
        next if ig_id.blank?

        return {
          ig_user_id: ig_id,
          page_id: page["id"].to_s,
          page_access_token: page["access_token"].to_s
        }
      rescue StandardError
        next
      end

      {}
    rescue StandardError
      {}
    end

    def prioritize_pages(pages)
      configured_id = ENV["FACEBOOK_PAGE_ID"].to_s
      return pages if configured_id.blank?

      prioritized, rest = pages.partition { |page| page["id"].to_s == configured_id }
      prioritized + rest
    end

    def parse_response(response)
      raise(response.parsed_response.dig("error", "message") || response.message) unless response.success?

      response.parsed_response.with_indifferent_access
    end

    def graph_base
      ENV.fetch("META_GRAPH_BASE", "https://graph.facebook.com")
    end

    def graph_version
      ENV.fetch("GRAPH_API_VERSION", "v19.0")
    end

    def build_graph_url(*segments)
      ([graph_base.delete_suffix("/")]+segments).join("/")
    end

    def instagram_login_mode?
      ENV.fetch("META_LOGIN_MODE", "instagram_login") == "instagram_login"
    end
  end
end
