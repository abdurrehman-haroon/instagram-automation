require "securerandom"

module Oauth
  class MetaController < ApplicationController
    FACEBOOK_LOGIN_SCOPES = %w[
      pages_show_list
      pages_read_engagement
      instagram_basic
      instagram_manage_messages
      instagram_manage_comments
    ].freeze

    def start
      ensure_oauth_env!
      state = SecureRandom.hex(10)
      session[:meta_oauth_state] = state
      redirect_to "#{facebook_oauth_authorize_url}?#{oauth_query(state).to_query}", allow_other_host: true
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
      context = lookup_instagram_context_via_pages(client)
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

      account.assign_attributes(attrs)
      account.save!(validate: false)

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
        scope: FACEBOOK_LOGIN_SCOPES.join(","),
        response_type: "code",
        state: state
      }
    end

    def facebook_oauth_authorize_url
      "https://www.facebook.com/#{graph_version}/dialog/oauth"
    end

    def exchange_short_lived_token(code)
      response = HTTParty.get(build_graph_url(graph_version, "oauth", "access_token"), query: {
        client_id: ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        redirect_uri: ENV.fetch("META_REDIRECT_URI"),
        code: code
      })
      parse_response(response)
    end

    def exchange_long_lived_token(short_lived_token)
      response = HTTParty.get(build_graph_url("oauth", "access_token"), query: {
        grant_type: "fb_exchange_token",
        client_id: ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        fb_exchange_token: short_lived_token
      })
      parse_response(response)
    end

    def lookup_instagram_context_via_pages(client)
      configured_context = lookup_configured_instagram_context(client)
      return configured_context if configured_context.present?

      pages_response = client.get("/me/accounts")
      pages = prioritize_pages(Array(pages_response["data"]))

      pages.each do |page|
        page_access_token = page["access_token"].to_s
        page_client = page_access_token.present? ? MetaGraph::Client.new(access_token: page_access_token) : client
        result = page_client.get("/#{page['id']}", query: { fields: "instagram_business_account,connected_instagram_account" })
        business_ig_id = result.dig("instagram_business_account", "id").to_s
        connected_ig_id = result.dig("connected_instagram_account", "id").to_s
        ig_id = business_ig_id.presence || connected_ig_id.presence

        next if ig_id.blank?

        return {
          ig_user_id: ig_id,
          page_id: page["id"].to_s,
          page_access_token: page_access_token
        }
      rescue StandardError
        next
      end

      {}
    rescue StandardError
      {}
    end

    def lookup_configured_instagram_context(client)
      configured_id = ENV["FACEBOOK_PAGE_ID"].to_s.strip
      return {} if configured_id.blank?

      result = client.get("/#{configured_id}", query: { fields: "name,access_token,instagram_business_account,connected_instagram_account" })
      business_ig_id = result.dig("instagram_business_account", "id").to_s
      connected_ig_id = result.dig("connected_instagram_account", "id").to_s
      ig_id = business_ig_id.presence || connected_ig_id.presence

      return {} if ig_id.blank?

      {
        ig_user_id: ig_id,
        page_id: configured_id,
        page_access_token: result["access_token"].to_s
      }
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
      ENV.fetch("GRAPH_API_VERSION", "v25.0")
    end

    def build_graph_url(*segments)
      ([graph_base.delete_suffix("/")] + segments).join("/")
    end
  end
end
