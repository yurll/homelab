#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/.env"

SONARR_URL="http://localhost:8989"
QBITTORRENT_API_URL="http://localhost:8080"
SONARR_QBITTORRENT_HOST="qbittorrent"
SONARR_ROOT_FOLDER="/tv"
QBITTORRENT_CATEGORY="tv"

trap 'echo "ERROR line ${LINENO}: ${BASH_COMMAND}" >&2' ERR

require() {
  : "${!1:?Missing required variable: $1}"
}

require SONARR__AUTH__APIKEY
require QBITTORRENT_USER
require QBITTORRENT_PASSWORD

sonarr_get() {
  curl -fsS \
    -H "X-Api-Key: ${SONARR__AUTH__APIKEY}" \
    "${SONARR_URL}${1}"
}

sonarr_post() {
  local path="$1"
  local body="$2"
  local tmp status

  tmp="$(mktemp)"
  status="$(
    curl -sS \
      -o "$tmp" \
      -w "%{http_code}" \
      -X POST \
      -H "X-Api-Key: ${SONARR__AUTH__APIKEY}" \
      -H "Content-Type: application/json" \
      --data "$body" \
      "${SONARR_URL}${path}"
  )"

  if [[ "$status" -lt 200 || "$status" -ge 300 ]]; then
    echo "Sonarr API failed: POST ${path} HTTP ${status}" >&2
    cat "$tmp" >&2
    echo >&2
    rm -f "$tmp"
    exit 1
  fi

  cat "$tmp"
  rm -f "$tmp"
}

wait_for_sonarr() {
  echo "Waiting for Sonarr..."
  until sonarr_get "/api/v3/system/status" >/dev/null; do
    sleep 2
  done
}

ensure_root_folder() {
  if sonarr_get "/api/v3/rootfolder" | jq -e ".[] | select(.path == \"${SONARR_ROOT_FOLDER}\")" >/dev/null; then
    echo "Sonarr root folder exists: ${SONARR_ROOT_FOLDER}"
    return
  fi

  sonarr_post "/api/v3/rootfolder" "{\"path\":\"${SONARR_ROOT_FOLDER}\"}" >/dev/null
  echo "Sonarr root folder created: ${SONARR_ROOT_FOLDER}"
}

qbit_login() {
  local cookie="$1"

  curl -fsS \
    -c "$cookie" \
    --data "username=${QBITTORRENT_USER}&password=${QBITTORRENT_PASSWORD}" \
    "${QBITTORRENT_API_URL}/api/v2/auth/login" >/dev/null
}

ensure_qbit_category() {
  local cookie="$1"

  if curl -fsS -b "$cookie" "${QBITTORRENT_API_URL}/api/v2/torrents/categories" \
    | jq -e "has(\"${QBITTORRENT_CATEGORY}\")" >/dev/null; then
    echo "qBittorrent category exists: ${QBITTORRENT_CATEGORY}"
    return
  fi

  curl -fsS \
    -b "$cookie" \
    --data "category=${QBITTORRENT_CATEGORY}&savePath=/downloads/tv" \
    "${QBITTORRENT_API_URL}/api/v2/torrents/createCategory" >/dev/null

  echo "qBittorrent category created: ${QBITTORRENT_CATEGORY}"
}

ensure_sonarr_download_client() {
  if sonarr_get "/api/v3/downloadclient" | jq -e '.[] | select(.name == "qBittorrent")' >/dev/null; then
    echo "Sonarr download client exists: qBittorrent"
    return
  fi

  sonarr_post "/api/v3/downloadclient" "{
    \"enable\": true,
    \"protocol\": \"torrent\",
    \"priority\": 1,
    \"removeCompletedDownloads\": true,
    \"removeFailedDownloads\": true,
    \"name\": \"qBittorrent\",
    \"implementation\": \"QBittorrent\",
    \"configContract\": \"QBittorrentSettings\",
    \"fields\": [
      {\"name\":\"host\",\"value\":\"${SONARR_QBITTORRENT_HOST}\"},
      {\"name\":\"port\",\"value\":8080},
      {\"name\":\"useSsl\",\"value\":false},
      {\"name\":\"urlBase\",\"value\":\"\"},
      {\"name\":\"username\",\"value\":\"${QBITTORRENT_USER}\"},
      {\"name\":\"password\",\"value\":\"${QBITTORRENT_PASSWORD}\"},
      {\"name\":\"tvCategory\",\"value\":\"${QBITTORRENT_CATEGORY}\"},
      {\"name\":\"tvImportedCategory\",\"value\":\"\"},
      {\"name\":\"recentTvPriority\",\"value\":0},
      {\"name\":\"olderTvPriority\",\"value\":0},
      {\"name\":\"initialState\",\"value\":0},
      {\"name\":\"sequentialOrder\",\"value\":false},
      {\"name\":\"firstAndLast\",\"value\":false},
      {\"name\":\"contentLayout\",\"value\":0}
    ]
  }" >/dev/null

  echo "Sonarr download client created: qBittorrent"
}

main() {
  wait_for_sonarr
  ensure_root_folder

  cookie="$(mktemp)"
  trap 'rm -f "$cookie"' EXIT

  qbit_login "$cookie"
  ensure_qbit_category "$cookie"
  ensure_sonarr_download_client

  echo "Sonarr bootstrap completed"
}

main "$@"
