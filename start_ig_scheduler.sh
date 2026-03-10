#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RAILS_PORT="3000"
ENV_FILE="$APP_DIR/.env"

cd "$APP_DIR"

compose_up() {
  if docker compose version >/dev/null 2>&1; then
    docker compose up -d
    return
  fi

  if command -v docker-compose >/dev/null 2>&1; then
    docker-compose up -d
    return
  fi

  echo "Neither 'docker compose' nor 'docker-compose' found. Install docker-compose-plugin or docker-compose."
  exit 1
}

compose_down() {
  if docker compose version >/dev/null 2>&1; then
    docker compose down --remove-orphans || true
    return
  fi

  if command -v docker-compose >/dev/null 2>&1; then
    docker-compose down --remove-orphans || true
    return
  fi
}

cleanup_previous_run() {
  echo "Cleaning previous IG Scheduler processes..."

  # Close prior gnome-terminal windows created by this script (best-effort).
  pkill -f "IG Scheduler - Rails" || true
  pkill -f "IG Scheduler - Sidekiq" || true
  pkill -f "IG Scheduler - ngrok" || true

  # Stop any previously launched service processes (best-effort).
  pkill -f "bin/rails s -p ${RAILS_PORT}" || true
  pkill -f "bundle exec sidekiq" || true
  pkill -f "ngrok http ${RAILS_PORT}" || true

  # Reset docker services so each start is clean.
  compose_down
}

cleanup_previous_run

# Start Postgres + Redis containers (support both Compose v2 and v1)
compose_up

wait_for_ngrok_url() {
  local attempts=20
  local json
  local url

  for _ in $(seq 1 "$attempts"); do
    json="$(curl -fsS http://127.0.0.1:4040/api/tunnels 2>/dev/null || true)"
    if [[ -n "$json" ]]; then
      url="$(ruby -rjson -e '
        payload = JSON.parse(STDIN.read)
        tunnel = Array(payload["tunnels"]).find { |t| t["public_url"].to_s.start_with?("https://") }
        puts tunnel["public_url"] if tunnel
      ' <<<"$json" 2>/dev/null || true)"
      if [[ -n "$url" ]]; then
        echo "$url"
        return 0
      fi
    fi
    sleep 1
  done

  return 1
}

upsert_env_var() {
  local key="$1"
  local value="$2"

  if [[ ! -f "$ENV_FILE" ]]; then
    printf '%s="%s"\n' "$key" "$value" > "$ENV_FILE"
    return
  fi

  if grep -q "^${key}=" "$ENV_FILE"; then
    sed -i "s|^${key}=.*|${key}=\"${value}\"|" "$ENV_FILE"
  else
    printf '%s="%s"\n' "$key" "$value" >> "$ENV_FILE"
  fi
}

read_env_var() {
  local key="$1"
  grep "^${key}=" "$ENV_FILE" 2>/dev/null | head -n1 | sed -E "s/^${key}=\"?([^\"]*)\"?/\1/" || true
}

ensure_env_default() {
  local key="$1"
  local value="$2"
  local current

  current="$(read_env_var "$key")"
  if [[ -z "$current" ]]; then
    upsert_env_var "$key" "$value"
  fi
}

ensure_webhook_verify_token() {
  local existing
  existing="$(grep '^META_WEBHOOK_VERIFY_TOKEN=' "$ENV_FILE" 2>/dev/null | head -n1 | sed -E 's/^META_WEBHOOK_VERIFY_TOKEN="?([^"]*)"?/\1/' || true)"

  if [[ -n "$existing" ]]; then
    echo "$existing"
    return 0
  fi

  local token
  token="$(ruby -rsecurerandom -e 'puts SecureRandom.hex(16)')"
  upsert_env_var "META_WEBHOOK_VERIFY_TOKEN" "$token"
  echo "$token"
}

update_meta_redirect_uri() {
  local ngrok_base_url="$1"
  local callback_url="${ngrok_base_url}/oauth/meta/callback"
  local webhook_url="${ngrok_base_url}/webhooks/meta/instagram"
  local login_mode
  local webhook_verify_token
  local previous_callback_url
  local previous_webhook_url
  local changed="false"
  local default_scopes

  previous_callback_url="$(read_env_var "META_REDIRECT_URI")"
  previous_webhook_url="$(read_env_var "META_WEBHOOK_CALLBACK_URL")"

  upsert_env_var "META_REDIRECT_URI" "$callback_url"
  upsert_env_var "META_WEBHOOK_CALLBACK_URL" "$webhook_url"
  webhook_verify_token="$(ensure_webhook_verify_token)"
  login_mode="$(read_env_var "META_LOGIN_MODE")"
  upsert_env_var "INSTAGRAM_DM_AUTO_REPLY_TEXT" "${INSTAGRAM_DM_AUTO_REPLY_TEXT:-Good morning!}"
  ensure_env_default "META_LOGIN_MODE" "facebook_login"
  if [[ "$login_mode" == "instagram_login" ]]; then
    default_scopes="instagram_business_basic,instagram_business_manage_messages,instagram_manage_comments"
  else
    default_scopes="pages_show_list,pages_read_engagement,business_management,instagram_basic,instagram_manage_messages,instagram_business_basic,instagram_business_manage_messages,instagram_manage_comments"
  fi
  ensure_env_default "META_OAUTH_SCOPES" "$default_scopes"

  if [[ "$previous_callback_url" != "$callback_url" ]] || [[ "$previous_webhook_url" != "$webhook_url" ]]; then
    changed="true"
  fi

  echo
  if [[ "$changed" == "true" ]]; then
    echo "ngrok URL changed. Updated .env values:"
    echo "  META_REDIRECT_URI=$callback_url"
    echo "  META_WEBHOOK_CALLBACK_URL=$webhook_url"
    echo "  META_WEBHOOK_VERIFY_TOKEN=$webhook_verify_token"
    echo
    echo "Update Meta Dashboard with these exact values:"
    echo "  App Domains:"
    echo "    ngrok-free.dev"
    echo "    ${ngrok_base_url#https://}"
    if [[ "$login_mode" == "instagram_login" ]]; then
      echo "  Instagram API (Instagram Login) > OAuth Redirect URI:"
    else
      echo "  Facebook Login for Business > OAuth Redirect URI:"
    fi
    echo "    $callback_url"
    echo "  Webhooks (Instagram object) > Callback URL:"
    echo "    $webhook_url"
    echo "  Webhooks (Instagram object) > Verify Token:"
    echo "    $webhook_verify_token"
    echo "  Required permissions/features:"
    if [[ "$login_mode" == "instagram_login" ]]; then
      echo "    instagram_business_basic"
      echo "    instagram_business_manage_messages"
      echo "    instagram_manage_comments"
    else
      echo "    pages_show_list"
      echo "    pages_read_engagement"
      echo "    business_management"
      echo "    instagram_basic"
      echo "    instagram_manage_messages"
      echo "    instagram_business_basic"
      echo "    instagram_business_manage_messages"
      echo "    instagram_manage_comments"
    fi
    echo "  Webhooks subscribe fields (Instagram):"
    echo "    messages"
    echo "    comments"
  else
    echo "ngrok URL unchanged."
    echo "  META_REDIRECT_URI=$callback_url"
    echo "  META_WEBHOOK_CALLBACK_URL=$webhook_url"
    echo "No Meta dashboard updates needed."
  fi
  echo
}

# Open terminals and run services
gnome-terminal --title="IG Scheduler - ngrok" -- bash -lc "ngrok http $RAILS_PORT; exec bash"

if NGROK_BASE_URL="$(wait_for_ngrok_url)"; then
  update_meta_redirect_uri "$NGROK_BASE_URL"
else
  echo "Warning: Could not detect ngrok URL from http://127.0.0.1:4040."
  echo "Make sure ngrok is running, then update META_REDIRECT_URI in .env manually."
  echo
fi

gnome-terminal --title="IG Scheduler - Rails" -- bash -lc "cd '$APP_DIR' && bin/rails s -p $RAILS_PORT; exec bash"
gnome-terminal --title="IG Scheduler - Sidekiq" -- bash -lc "cd '$APP_DIR' && bundle exec sidekiq; exec bash"
