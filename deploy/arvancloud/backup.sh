#!/usr/bin/env bash
# Nightly logical backup. Keeps the last 7 local copies.
set -euo pipefail
cd "$(dirname "$0")"

set -a
# shellcheck disable=SC1091
. ./.env.production
set +a

mkdir -p backups
FILE="backups/calcom-$(date +%F-%H%M).sql.gz"
docker compose --env-file .env.production -f docker-compose.prod.yml exec -T database \
  pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB" | gzip > "$FILE"
find backups -type f -name 'calcom-*.sql.gz' -mtime +7 -delete
echo "backup written: $FILE"
