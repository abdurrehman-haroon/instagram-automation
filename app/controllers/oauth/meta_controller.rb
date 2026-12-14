require "securerandom"

module Oauth
  class MetaController < ApplicationController
    class ConnectionError < StandardError; end

    LOGIN_URL = "https://www.facebook.com/dialog/oauth".freeze
    REQUIRED_ENV = %w[META_APP_ID META_APP_SECRET META_REDIRECT_URI META_LOGIN_CONFIG_ID].freeze

    # Unified Login: people sign in with Instagram or Facebook. The permissions come from the login
    # configuration in the Meta dashboard, not from this request.
    def start
      ensure_oauth_env!
      state = SecureRandom.hex(10)
      session[:meta_oauth_state] = state
      redirect_to "#{LOGIN_URL}?#{oauth_query(state).to_query}", allow_other_host: true
    rescue ConnectionError => e
      redirect_to instagram_settings_path, alert: e.message
    end

    def callback
      unless valid_oauth_state?(session.delete(:meta_oauth_state))
        redirect_to root_path, alert: "Invalid OAuth state" and return
      end

      if params[:error].present?
        redirect_to root_path, alert: params[:error_description] || params[:error] and return
      end

      token = exchange_code(params[:code])
      subscribed = Meta::ConnectAccount.new(access_token: token.fetch("access_token"), expires_in: token["expires_in"]).call
      redirect_to root_path, connection_flash(subscribed)
    rescue ConnectionError, Meta::ConnectAccount::Error, MetaGraph::Error => e
      redirect_to root_path, alert: e.message
    end

    private

    # A missing state must never match a session that has no pending OAuth flow.
    def valid_oauth_state?(expected)
      expected.present? && ActiveSupport::SecurityUtils.secure_compare(expected, params[:state].to_s)
    end

    def ensure_oauth_env!
      missing = REQUIRED_ENV.reject { |key| ENV[key].present? }
      raise ConnectionError, "Missing ENV vars: #{missing.join(', ')}" if missing.any?
    end

    def oauth_query(state)
      {
        client_id: ENV.fetch("META_APP_ID"),
        config_id: ENV.fetch("META_LOGIN_CONFIG_ID"),
        redirect_uri: ENV.fetch("META_REDIRECT_URI"),
        response_type: "code",
        # Always offer both the Instagram and Facebook sign-in options.
        prompt: "login",
        state: state
      }
    end

    def exchange_code(code)
      MetaGraph::Client.new(access_token: nil).get("/oauth/access_token", query: {
        client_id: ENV.fetch("META_APP_ID"),
        client_secret: ENV.fetch("META_APP_SECRET"),
        redirect_uri: ENV.fetch("META_REDIRECT_URI"),
        code: code
      })
    end
  end
end
