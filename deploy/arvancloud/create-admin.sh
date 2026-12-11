#!/usr/bin/env bash
# Create the first admin account via the app's own setup endpoint (only works
# while the user table is empty), then switch that account to Persian.
# Prints the credentials once and stores them in /root/calcom-admin.txt.
set -euo pipefail

cd "$(dirname "$0")"

set -a
# shellcheck disable=SC1091
. ./.env.production
set +a

EMAIL="${ADMIN_EMAIL:-admin@${APP_HOST}}"
USERNAME="${ADMIN_USERNAME:-admin}"
FULL_NAME="${ADMIN_NAME:-مدیر سامانه}"
PASSWORD="${ADMIN_PASSWORD:-$(openssl rand -base64 18 | tr -d '/+=' | cut -c1-20)Aa1}"

echo "Creating admin ${EMAIL} ..."
curl -fsS -X POST "http://127.0.0.1:3000/api/auth/setup" \
  -H 'Content-Type: application/json' \
  --data "{\"username\":\"${USERNAME}\",\"full_name\":\"${FULL_NAME}\",\"email_address\":\"${EMAIL}\",\"password\":\"${PASSWORD}\"}"
echo

docker compose --env-file .env.production -f docker-compose.prod.yml exec -T database \
  psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 \
  -c "UPDATE \"User\" SET locale = 'fa' WHERE email = '${EMAIL}';"

{
  echo "url:      https://${APP_HOST}"
  echo "email:    ${EMAIL}"
  echo "username: ${USERNAME}"
  echo "password: ${PASSWORD}"
} | tee /root/calcom-admin.txt
chmod 600 /root/calcom-admin.txt

echo "--- verify ---"
curl -sk -o /tmp/calcom-home.html -w 'https status: %{http_code}\n' "https://${APP_HOST}/"
grep -o 'lang="[^"]*"' /tmp/calcom-home.html | head -1
grep -o 'dir="[^"]*"' /tmp/calcom-home.html | head -1
