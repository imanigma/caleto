#!/usr/bin/env bash
# Create the first admin account via the app's own setup endpoint. If an admin
# already exists (setup refuses), reset its password instead so this script is
# safe to re-run. Sets the account locale to Persian and prints credentials
# once, also stored in /root/calcom-admin.txt.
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

COMPOSE="docker compose --env-file .env.production -f docker-compose.prod.yml"

psql() {
  $COMPOSE exec -T database psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 "$@"
}

echo "Creating admin ${EMAIL} ..."
RESPONSE="$(curl -sS -X POST "http://127.0.0.1:3000/api/auth/setup" \
  -H 'Content-Type: application/json' \
  --data "{\"username\":\"${USERNAME}\",\"full_name\":\"${FULL_NAME}\",\"email_address\":\"${EMAIL}\",\"password\":\"${PASSWORD}\"}" || true)"
echo "$RESPONSE"

if ! echo "$RESPONSE" | grep -q "created successfully"; then
  echo "Setup refused (admin exists); resetting password instead."
  # bcryptjs lives in the app image; hash there so no crypto tooling is needed on the host.
  HASH="$($COMPOSE exec -T calcom node -e \
    'require("bcryptjs").hash(process.argv[1], 12).then((h) => console.log(h))' "$PASSWORD")"
  psql -c "UPDATE \"UserPassword\" SET hash = '${HASH}' WHERE \"userId\" = (SELECT id FROM users WHERE email = '${EMAIL}');"
fi

psql -c "UPDATE users SET locale = 'fa' WHERE email = '${EMAIL}';"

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
