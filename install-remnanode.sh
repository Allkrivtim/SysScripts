#!/usr/bin/env bash
set -euo pipefail
PANEL="${PANEL:?}"          # https://panel.example.com
TOKEN="${TOKEN:?}"          # API token
PORT="${PORT:-2222}"
api() {
  curl -sS -X "$1" "${PANEL%/}/api$2" \
    -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" \
    ${3:+-d "$3"}
}
IP=$(curl -sS4 https://api.ipify.org)
NAME="node-$(tr -dc a-z0-9 </dev/urandom | head -c6)"
CC=$(shuf -e NL DE FR SE FI US -n1)
# secret + profile из панели
SECRET=$(api GET /keygen | jq -r '.response.pubKey')
P=$(api GET /config-profiles)
PROFILE=$(jq -r '.response.configProfiles[0].uuid' <<<"$P")
INBOUNDS=$(jq -c --arg p "$PROFILE" \
  '[.response.configProfiles[]|select(.uuid==$p)|.inbounds[].uuid]' <<<"$P")
# создать ноду
RESP=$(api POST /nodes "$(jq -n \
  --arg n "$NAME" --arg a "$IP" --arg c "$CC" --arg p "$PROFILE" \
  --argjson port "$PORT" --argjson inb "$INBOUNDS" \
  '{name:$n,address:$a,port:$port,countryCode:$c,
    configProfile:{activeConfigProfileUuid:$p,activeInbounds:$inb}}')")
jq -e '.response.uuid' >/dev/null <<<"$RESP" || { echo "$RESP" >&2; exit 1; }
# поднять
mkdir -p /opt/remnanode && cd /opt/remnanode
cat > .env <<EOF
NODE_PORT=$PORT
SECRET_KEY=$SECRET
EOF
chmod 600 .env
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
