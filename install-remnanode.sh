#!/usr/bin/env bash
set -euo pipefail

PANEL="${RW_PANEL:?RW_PANEL not set}"
TOKEN="${RW_TOKEN:?RW_TOKEN not set}"
PORT="${RW_PORT:-2222}"

api() {
  curl -sS -X "$1" "${PANEL%/}/api$2" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    ${3:+-d "$3"}
}

IP=$(curl -sS4 https://api.ipify.org)
NAME="node-$(printf %06x $((RANDOM * RANDOM % 16777216)))"
CCS=(NL DE FR SE FI US)
CC=${CCS[RANDOM % ${#CCS[@]}]}

SECRET=$(api GET /keygen | jq -r '.response.pubKey')
[[ -n "$SECRET" && "$SECRET" != null ]] || { echo "no secret from /api/keygen" >&2; exit 1; }

P=$(api GET /config-profiles)
PROFILE=$(jq -r '.response.configProfiles[0].uuid' <<<"$P")
INBOUNDS=$(jq -c --arg p "$PROFILE" \
  '[.response.configProfiles[]|select(.uuid==$p)|.inbounds[].uuid]' <<<"$P")
[[ "$INBOUNDS" != "[]" ]] || { echo "profile has no inbounds" >&2; exit 1; }

RESP=$(api POST /nodes "$(jq -n \
  --arg n "$NAME" --arg a "$IP" --arg c "$CC" --arg p "$PROFILE" \
  --argjson port "$PORT" --argjson inb "$INBOUNDS" \
  '{name:$n,address:$a,port:$port,countryCode:$c,
    configProfile:{activeConfigProfileUuid:$p,activeInbounds:$inb}}')")
jq -e '.response.uuid' >/dev/null <<<"$RESP" || { echo "panel: $RESP" >&2; exit 1; }

mkdir -p /opt/remnanode
cd /opt/remnanode

umask 077
cat > .env <<EOF
NODE_PORT=$PORT
SECRET_KEY=$SECRET
EOF
umask 022

cat > docker-compose.yml <<'EOF'
services:
  remnanode:
    container_name: remnanode
    hostname: remnanode
    image: remnawave/node:latest
    restart: always
    network_mode: host
    env_file: .env
    cap_add: [NET_ADMIN]
EOF

ufw allow "$PORT/tcp"
docker compose up -d

echo "NODE: $NAME  $IP:$PORT  $CC"
