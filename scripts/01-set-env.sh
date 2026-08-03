#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${ROOT_DIR}/.env"

put() {
  local key="$1"
  local value="$2"

  grep -q "^${key}=" "$ENV_FILE" 2>/dev/null || {
    printf '%s=%s\n' "$key" "$value" >> "$ENV_FILE"
  }
}

secret_hex() {
  openssl rand -hex 16
}

secret_password() {
  openssl rand -base64 32 | tr -d '\n'
}

mkdir -p "$ROOT_DIR"
touch "$ENV_FILE"

put TZ "Europe/Madrid"
put PUID "1000"
put PGID "1000"
put DOCKER_NETWORK "media"

put SONARR__AUTH__APIKEY "$(secret_hex)"
put RADARR__AUTH__APIKEY "$(secret_hex)"
put PROWLARR__AUTH__APIKEY "$(secret_hex)"

put QBITTORRENT_USER "admin"
put QBITTORRENT_PASSWORD "$(secret_password)"

put JELLYSEERR_API_KEY "$(secret_hex)"

set -a
source "$ENV_FILE"
set +a

docker network inspect "$DOCKER_NETWORK" >/dev/null 2>&1 || \
  docker network create "$DOCKER_NETWORK" >/dev/null

echo "Initialized:"
echo "  env:     $ENV_FILE"
echo "  network: $DOCKER_NETWORK"
