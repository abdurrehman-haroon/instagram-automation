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
    # A backup suffix is the only form of -i that both macOS and Linux accept.
    sed -i.bak "s|^${key}=.*|${key}=\"${value}\"|" "$ENV_FILE"
    rm -f "$ENV_FILE.bak"
  else
    # Without this, a file that does not end in a newline gets the setting glued onto its last line.
    if [[ -s "$ENV_FILE" && -n "$(tail -c1 "$ENV_FILE")" ]]; then
      echo >> "$ENV_FILE"
    fi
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
  token="$(openssl rand -hex 16)"
  upsert_env_var "META_WEBHOOK_VERIFY_TOKEN" "$token"
  echo "$token"
}

check_prerequisites() {
  if ! docker info >/dev/null 2>&1; then
    echo "Docker is not running. Open OrbStack or Docker Desktop, then try again."
    exit 1
  fi

  if [[ ! -f "$ENV_FILE" ]]; then
    echo "Missing .env. Create it first: the README lists the settings."
    exit 1
  fi

  local key
  local missing=""
  for key in SMTP_ADDRESS SMTP_DOMAIN SMTP_USERNAME SMTP_PASSWORD; do
    [[ -n "$(read_env_var "$key")" ]] || missing="$missing $key"
  done
  if [[ -n "$missing" ]]; then
    echo "Fill in these settings in .env first:$missing"
    exit 1
  fi

  for key in GROQ_API_KEY META_APP_SECRET; do
    [[ -n "$(read_env_var "$key")" ]] || echo "Note: $key is empty, so the bot cannot answer messages yet."
  done
}

# Only reports: the port may belong to another app, or to Docker itself.
ensure_port_free() {
  local port="$1"

  if command -v lsof >/dev/null 2>&1 && lsof -nP -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1; then
    echo "Port ${port} is used by another program. Close it, then try again:"
    lsof -nP -iTCP:"$port" -sTCP:LISTEN
    exit 1
  fi
}

wait_for_ngrok_url() {
  local attempts=30
  local json
  local url

  for _ in $(seq 1 "$attempts"); do
    json="$(curl -fsS "$NGROK_API_URL" 2>/dev/null || true)"
    if [[ -n "$json" ]]; then
      url="$(grep -oE '"public_url":"https://[^"]+"' <<<"$json" | head -n1 | cut -d'"' -f4 || true)"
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
  ensure_port_free "$RAILS_PORT"
  ensure_port_free "$NGROK_API_PORT"
}

start_infrastructure() {
  echo "Starting Docker infrastructure..."
  compose up -d postgres redis
}

prepare_app() {
  echo "Building the app and preparing the database. The first run takes a few minutes..."
  compose build web sidekiq
  if ! compose run --rm web bin/rails db:prepare; then
    echo
    echo "Preparing the database failed. Fix the error above, then run:"
    echo "  docker compose run --rm web bin/rails db:prepare db:seed"
    exit 1
  fi
  compose run --rm web bin/rails tailwindcss:build
}

wait_for_web() {
  echo "Waiting for the app to start..."
  for _ in $(seq 1 60); do
    if curl -fsS "http://localhost:${RAILS_PORT}/up" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done

  echo "The app did not start. Its last log lines:"
  compose logs --tail 40 web
  exit 1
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

check_prerequisites
cleanup_previous_run
start_infrastructure
prepare_app
start_app_services

if [[ -z "$(read_env_var "NGROK_AUTHTOKEN")" ]]; then
  echo "NGROK_AUTHTOKEN is empty, so Meta cannot send messages to this computer. The dashboard still works."
else
  start_ngrok
  if NGROK_BASE_URL="$(wait_for_ngrok_url)"; then
    update_meta_redirect_uri "$NGROK_BASE_URL"
    echo "Recreating web and sidekiq so they pick up the updated .env values..."
    compose up -d --force-recreate --no-deps web sidekiq
  else
    echo "Warning: Could not detect ngrok URL from $NGROK_API_URL"
    echo "Check the ngrok container logs:"
    echo "  docker compose logs -f ngrok"
    exit 1
  fi
fi

wait_for_web
show_status
