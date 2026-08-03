#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source .env

DEFAULT_SERVER_IP="192.168.1.50"

: "${SONARR__AUTH__APIKEY:?SONARR__AUTH__APIKEY is required}"
: "${QBIT_USER:?QBIT_USER is required}"
: "${QBIT_PASSWORD:?QBIT_PASSWORD is required}"

SONARR_URL="${SONARR_URL:-http://127.0.0.1:8989}"
QBIT_HOST="${QBIT_HOST:-${DEFAULT_SERVER_IP}}"
QBIT_PORT="${QBIT_PORT:-8080}"
SONARR_ROOT_FOLDER="${SONARR_ROOT_FOLDER:-/tv}"

api_get() {
  curl -fsS \
    -H "X-Api-Key: ${SONARR__AUTH__APIKEY}" \
    "$SONARR_URL$1"
}

api_post() {
  curl -fsS \
    -X POST \
    -H "X-Api-Key: ${SONARR__AUTH__APIKEY}" \
    -H "Content-Type: application/json" \
    --data "$2" \
    "$SONARR_URL$1"
}

echo "Waiting for Sonarr..."
until api_get "/api/v3/system/status" >/dev/null; do
  sleep 2
done

echo "Checking root folder: ${SONARR_ROOT_FOLDER}"
if api_get "/api/v3/rootfolder" | grep -q "\"path\":\"${SONARR_ROOT_FOLDER}\""; then
  echo "Root folder already exists"
else
  api_post "/api/v3/rootfolder" "{\"path\":\"${SONARR_ROOT_FOLDER}\"}" >/dev/null
  echo "Root folder added"
fi

echo "Checking qBittorrent download client"
if api_get "/api/v3/downloadclient" | grep -q '"name":"qBittorrent"'; then
  echo "qBittorrent already exists"
else
  api_post "/api/v3/downloadclient" "{
    \"enable\": true,
    \"protocol\": \"torrent\",
    \"priority\": 1,
    \"removeCompletedDownloads\": true,
    \"removeFailedDownloads\": true,
    \"name\": \"qBittorrent\",
    \"implementation\": \"QBittorrent\",
    \"configContract\": \"QBittorrentSettings\",
    \"fields\": [
      {\"name\":\"host\",\"value\":\"${QBIT_HOST}\"},
      {\"name\":\"port\",\"value\":${QBIT_PORT}},
      {\"name\":\"useSsl\",\"value\":false},
      {\"name\":\"urlBase\",\"value\":\"\"},
      {\"name\":\"username\",\"value\":\"${QBIT_USER}\"},
      {\"name\":\"password\",\"value\":\"${QBIT_PASSWORD}\"},
      {\"name\":\"tvCategory\",\"value\":\"tv\"},
      {\"name\":\"recentTvPriority\",\"value\":0},
      {\"name\":\"olderTvPriority\",\"value\":0},
      {\"name\":\"initialState\",\"value\":0}
    ]
  }" >/dev/null
  echo "qBittorrent added"
fi

echo "Sonarr bootstrap completed"
