#!/usr/bin/env bash
set -euo pipefail

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="$APP_DIR/.env"
RAILS_PORT="3000"
NGROK_API_URL="http://127.0.0.1:4040/api/tunnels"
NGROK_API_PORT="4040"

cd "$APP_DIR"

compose() {
  if docker compose version >/dev/null 2>&1; then
    docker compose "$@"
    return
  fi

  if command -v docker-compose >/dev/null 2>&1; then
    docker-compose "$@"
    return
  fi

  echo "Neither 'docker compose' nor 'docker-compose' found. Install docker-compose-plugin or docker-compose."
  exit 1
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

ensure_webhook_verify_token() {
  local existing
  existing="$(read_env_var "META_WEBHOOK_VERIFY_TOKEN")"

  if [[ -n "$existing" ]]; then
    echo "$existing"
    return 0
  fi

  local token
  token="$(ruby -rsecurerandom -e 'puts SecureRandom.hex(16)')"
  upsert_env_var "META_WEBHOOK_VERIFY_TOKEN" "$token"
  echo "$token"
}

ensure_ngrok_authtoken() {
  local token
  token="$(read_env_var "NGROK_AUTHTOKEN")"

  if [[ -z "$token" ]]; then
    echo "Missing NGROK_AUTHTOKEN in .env"
    echo "Add your ngrok auth token to .env before running this script."
    exit 1
  fi
}

free_host_port() {
  local port="$1"
  local pids=""

  if command -v lsof >/dev/null 2>&1; then
    pids="$(lsof -ti tcp:${port} 2>/dev/null || true)"
  elif command -v fuser >/dev/null 2>&1; then
    pids="$(fuser ${port}/tcp 2>/dev/null || true)"
  fi

  if [[ -n "$pids" ]]; then
    echo "Freeing host port ${port} by stopping PID(s): $pids"
    kill $pids 2>/dev/null || true
    sleep 1
    kill -9 $pids 2>/dev/null || true
  fi
}

wait_for_ngrok_url() {
  local attempts=30
  local json
  local url

  for _ in $(seq 1 "$attempts"); do
    json="$(curl -fsS "$NGROK_API_URL" 2>/dev/null || true)"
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

update_meta_redirect_uri() {
  local ngrok_base_url="$1"
  local callback_url="${ngrok_base_url}/oauth/meta/callback"
  local webhook_url="${ngrok_base_url}/webhooks/meta/instagram"
  local webhook_verify_token
  local previous_callback_url
  local previous_webhook_url
  local changed="false"

  previous_callback_url="$(read_env_var "META_REDIRECT_URI")"
  previous_webhook_url="$(read_env_var "META_WEBHOOK_CALLBACK_URL")"

  upsert_env_var "META_REDIRECT_URI" "$callback_url"
  upsert_env_var "META_WEBHOOK_CALLBACK_URL" "$webhook_url"
  webhook_verify_token="$(ensure_webhook_verify_token)"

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
    echo "  Instagram > API setup with Unified login > Redirect URL (also in the login configuration):"
    echo "    $callback_url"
    echo "  Webhooks (Instagram object) > Callback URL:"
    echo "    $webhook_url"
    echo "  Webhooks (Instagram object) > Verify Token:"
    echo "    $webhook_verify_token"
    echo "  Required permissions/features:"
    echo "    instagram_basic"
    echo "    instagram_manage_messages"
    echo "    instagram_manage_comments"
    echo "  Webhooks subscribe fields (Instagram):"
    echo "    messages"
    echo "    messaging_postbacks"
    echo "    message_reactions"
    echo "    comments"
  else
    echo "ngrok URL unchanged."
    echo "  META_REDIRECT_URI=$callback_url"
    echo "  META_WEBHOOK_CALLBACK_URL=$webhook_url"
    echo "No Meta dashboard updates needed."
  fi
  echo
}

cleanup_previous_run() {
  echo "Stopping existing IG Scheduler containers..."
  compose down --remove-orphans || true
  free_host_port "$RAILS_PORT"
  free_host_port "$NGROK_API_PORT"
}

start_infrastructure() {
  echo "Starting Docker infrastructure..."
  compose up -d postgres redis
}

start_app_services() {
  echo "Starting web and sidekiq containers..."
  compose up -d web sidekiq
}

start_ngrok() {
  echo "Starting ngrok container..."
  compose up -d ngrok
}

show_status() {
  echo
  compose ps
  echo
  echo "IG Scheduler is running in Docker."
  echo "  Rails: http://localhost:${RAILS_PORT}"
  echo "  ngrok API: $NGROK_API_URL"
  echo
  echo "Useful commands:"
  echo "  docker compose logs -f web"
  echo "  docker compose logs -f sidekiq"
  echo "  docker compose logs -f ngrok"
  echo "  docker compose down"
}

ensure_ngrok_authtoken
cleanup_previous_run
start_infrastructure
start_app_services
start_ngrok

if NGROK_BASE_URL="$(wait_for_ngrok_url)"; then
  update_meta_redirect_uri "$NGROK_BASE_URL"
  echo "Restarting web and sidekiq so they pick up updated .env values..."
  compose restart web sidekiq
else
  echo "Warning: Could not detect ngrok URL from $NGROK_API_URL"
  echo "Check the ngrok container logs:"
  echo "  docker compose logs -f ngrok"
  exit 1
fi

show_status
