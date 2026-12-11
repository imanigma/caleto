#!/usr/bin/env bash
# Quick diagnostics for the production stack: Caddy logs, TLS via loopback
# (bypasses DNS/hairpin), and the app container directly.
set -uo pipefail

cd "$(dirname "$0")"

set -a
# shellcheck disable=SC1091
. ./.env.production
set +a

COMPOSE="docker compose --env-file .env.production -f docker-compose.prod.yml"

echo "--- caddy logs ---"
$COMPOSE logs --tail 30 caddy

echo "--- https via loopback ---"
curl -skL -o /tmp/calcom-home.html -w 'local https: %{http_code} %{url_effective}\n' \
  --resolve "${APP_HOST}:443:127.0.0.1" "https://${APP_HOST}/"
grep -o 'lang="[^"]*"' /tmp/calcom-home.html | head -1
grep -o 'dir="[^"]*"' /tmp/calcom-home.html | head -1

echo "--- app direct ---"
curl -s -o /dev/null -w 'app: %{http_code}\n' http://127.0.0.1:3000/
