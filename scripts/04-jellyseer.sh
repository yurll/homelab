#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${ROOT_DIR}/.env"

trap 'echo "ERROR line ${LINENO}: ${BASH_COMMAND}" >&2' ERR

JELLYSEERR_API_KEY="$(
  docker exec jellyseerr cat /app/config/settings.json | jq -r '.main.apiKey'
)"

: "${JELLYSEERR_API_KEY:?missing}"
: "${SONARR__AUTH__APIKEY:?missing}"
: "${RADARR__AUTH__APIKEY:?missing}"

JELLYSEERR_URL="http://localhost:5055"

SONARR_PROFILE_JSON="$(
  curl -fsS \
    -H "X-Api-Key: ${SONARR__AUTH__APIKEY}" \
    http://localhost:8989/api/v3/qualityprofile \
    | jq -r '.[0]'
)"

SONARR_PROFILE_ID="$(echo "$SONARR_PROFILE_JSON" | jq -r '.id')"
SONARR_PROFILE_NAME="$(echo "$SONARR_PROFILE_JSON" | jq -r '.name')"

RADARR_PROFILE_JSON="$(
  curl -fsS \
    -H "X-Api-Key: ${RADARR__AUTH__APIKEY}" \
    http://localhost:7878/api/v3/qualityprofile \
    | jq '.[0]'
)"

RADARR_PROFILE_ID="$(echo "$RADARR_PROFILE_JSON" | jq -r '.id')"
RADARR_PROFILE_NAME="$(echo "$RADARR_PROFILE_JSON" | jq -r '.name')"

jellyseerr_get() {
  curl -fsS \
    -H "X-Api-Key: ${JELLYSEERR_API_KEY}" \
    "${JELLYSEERR_URL}${1}"
}

jellyseerr_request() {
  local method="$1"
  local path="$2"
  local body="${3:-}"
  local tmp status

  tmp="$(mktemp)"

  if [[ -n "$body" ]]; then
    status="$(
      curl -sS \
        -o "$tmp" \
        -w "%{http_code}" \
        -X "$method" \
        -H "X-Api-Key: ${JELLYSEERR_API_KEY}" \
        -H "Content-Type: application/json" \
        --data "$body" \
        "${JELLYSEERR_URL}${path}"
    )"
  else
    status="$(
      curl -sS \
        -o "$tmp" \
        -w "%{http_code}" \
        -X "$method" \
        -H "X-Api-Key: ${JELLYSEERR_API_KEY}" \
        "${JELLYSEERR_URL}${path}"
    )"
  fi

  if [[ "$status" -lt 200 || "$status" -ge 300 ]]; then
    echo "Jellyseerr API failed: ${method} ${path} HTTP ${status}" >&2
    cat "$tmp" >&2
    echo >&2
    rm -f "$tmp"
    exit 1
  fi

  cat "$tmp"
  rm -f "$tmp"
}

jellyseerr_get() {
  jellyseerr_request GET "$1"
}

jellyseerr_post() {
  jellyseerr_request POST "$1" "$2"
}

jellyseerr_put() {
  jellyseerr_request PUT "$1" "$2"
}

wait_for_jellyseerr() {
  echo "Waiting for Jellyseerr..."
  until jellyseerr_get "/api/v1/status" >/dev/null; do
    sleep 2
  done
}

ensure_sonarr() {
  SONARR_PAYLOAD="$(
  cat <<EOF
{
  "name": "Sonarr",
  "hostname": "sonarr",
  "port": 8989,
  "apiKey": "${SONARR__AUTH__APIKEY}",
  "useSsl": false,
  "baseUrl": "",
  "activeProfileId": ${SONARR_PROFILE_ID},
  "activeProfileName": "${SONARR_PROFILE_NAME}",
  "activeDirectory": "/tv",
  "activeAnimeProfileId": ${SONARR_PROFILE_ID},
  "activeAnimeProfileName": "${SONARR_PROFILE_NAME}",
  "activeAnimeDirectory": "/tv",
  "is4k": false,
  "isDefault": true,
  "enableSeasonFolders": true,
  "syncEnabled": true,
  "externalUrl": ""
}
EOF
)"

  SONARR_EXISTING_ID="$(
    jellyseerr_get "/api/v1/settings/sonarr" \
      | jq -r '.[] | select(.name == "Sonarr") | .id'
  )"

  if [[ -n "${SONARR_EXISTING_ID}" ]]; then
    jellyseerr_put "/api/v1/settings/sonarr/${SONARR_EXISTING_ID}" "$SONARR_PAYLOAD" >/dev/null
    echo "Jellyseerr Sonarr service updated"
  else
    jellyseerr_post "/api/v1/settings/sonarr" "$SONARR_PAYLOAD" >/dev/null
    echo "Jellyseerr Sonarr service created"
  fi
}

ensure_radarr() {
  if jellyseerr_get "/api/v1/settings/radarr" \
    | jq -e '.[] | select(.name == "Radarr")' >/dev/null; then
    echo "Jellyseerr Radarr service exists"
    return
  fi

RADARR_PAYLOAD="$(
  cat <<EOF
{
  "name": "Radarr",
  "hostname": "radarr",
  "port": 7878,
  "apiKey": "${RADARR__AUTH__APIKEY}",
  "useSsl": false,
  "baseUrl": "",
  "activeProfileId": ${RADARR_PROFILE_ID},
  "activeProfileName": "${RADARR_PROFILE_NAME}",
  "activeDirectory": "/movies",
  "minimumAvailability": "released",
  "is4k": false,
  "isDefault": true,
  "externalUrl": ""
}
EOF
)"

  jellyseerr_post "/api/v1/settings/radarr" "$RADARR_PAYLOAD" >/dev/null

  echo "Jellyseerr Radarr service created"
}

main() {
  wait_for_jellyseerr
  ensure_sonarr
  ensure_radarr
  echo "Jellyseerr bootstrap completed"
}

main "$@"
