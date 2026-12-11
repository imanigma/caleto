#!/usr/bin/env bash
# Rebuild the Cal.diy image and restart the stack. Safe to re-run; Docker reuses
# cached layers, so a retry after a failed step only redoes the remaining work.
# Output is mirrored to /var/log/calcom-rebuild.log for later inspection.
set -euo pipefail

cd "$(dirname "$0")"

exec > >(tee -a /var/log/calcom-rebuild.log) 2>&1
echo "=== rebuild started $(date -Is) ==="

set -a
# shellcheck disable=SC1091
. ./.env.production
set +a

if [ -z "${BUILD_DATABASE_URL:-}" ]; then
  BUILD_DATABASE_URL="postgresql://${POSTGRES_USER}:${POSTGRES_PASSWORD}@127.0.0.1:5432/${POSTGRES_DB}"
  export BUILD_DATABASE_URL
fi

echo "--- database up ---"
docker compose --env-file .env.production -f docker-compose.prod.yml up -d database
for _ in $(seq 1 60); do
  if docker compose --env-file .env.production -f docker-compose.prod.yml exec -T database \
    pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

echo "--- building calcom ---"
DOCKER_BUILDKIT=0 docker compose --env-file .env.production -f docker-compose.prod.yml build calcom

echo "--- starting stack ---"
docker compose --env-file .env.production -f docker-compose.prod.yml up -d
# Caddy reads its Caddyfile only at start; force a reload after config changes.
docker compose --env-file .env.production -f docker-compose.prod.yml up -d --force-recreate caddy

echo "=== rebuild finished $(date -Is) ==="
docker compose --env-file .env.production -f docker-compose.prod.yml ps
