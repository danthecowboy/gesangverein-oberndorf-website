#!/usr/bin/env bash
# Holt die nächsten Proben und Auftritte aus der Konzertmeister-API
# und schreibt sie nach data/konzertmeister.json (wird von Hugo gerendert).
#
# Benötigt: curl, jq und die Umgebungsvariable KONZERTMEISTER_API_KEY.
# API-Doku: https://redocly.github.io/redoc/?url=https://rest.konzertmeister.app/v3/api-docs/m2m
set -euo pipefail

API_URL="https://rest.konzertmeister.app/api/v4/org/m2m/appointments"
OUT="${1:-data/konzertmeister.json}"

if [[ -z "${KONZERTMEISTER_API_KEY:-}" ]]; then
  echo "::warning::KONZERTMEISTER_API_KEY nicht gesetzt – überspringe Abruf der Termine."
  exit 0
fi

# $1 = Termintyp (1 = Probe, 2 = Auftritt)
fetch() {
  curl -sS --fail --max-time 30 \
    -X POST "$API_URL" \
    -H "X-KM-ORG-API-KEY: ${KONZERTMEISTER_API_KEY}" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json" \
    -d "{\"typeIds\":[$1],\"dateMode\":\"UPCOMING\",\"sortMode\":\"STARTDATE\",\"activationStatusList\":[\"ACTIVE\"],\"page\": 0}"
}

# Nur unkritische Felder übernehmen (keine Beschreibungen, keine leaderOnly-Infos).
# Mehrere Termine speichern, damit das Template auch dann noch einen
# zukünftigen Termin findet, wenn der Build ein paar Tage alt ist.
reduce='[ .[] | select(.active != false) | {
    name,
    start,
    end,
    timeUndefined,
    location: (.location.name // .room.name // null),
    address: (.location.formattedAddress // null)
  } ] | sort_by(.start) | .[:5]'

if ! proben=$(fetch 1 | jq "$reduce") || ! auftritte=$(fetch 2 | jq "$reduce"); then
  echo "::warning::Konzertmeister-API nicht erreichbar – Termine werden nicht angezeigt."
  exit 0
fi

mkdir -p "$(dirname "$OUT")"
jq -n \
  --argjson proben "$proben" \
  --argjson auftritte "$auftritte" \
  --arg updated "$(date -Iseconds)" \
  '{updated: $updated, proben: $proben, auftritte: $auftritte}' > "$OUT"

echo "Termine nach $OUT geschrieben: $(jq '.proben | length' "$OUT") Proben, $(jq '.auftritte | length' "$OUT") Auftritte."
