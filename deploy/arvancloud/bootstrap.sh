#!/usr/bin/env bash
# One-shot bootstrap for a fresh Ubuntu 24.04 ArvanCloud VM.
# Usage: bash bootstrap.sh [app-host]
# If app-host is omitted, it is derived from the public IP as <ip>.sslip.io.
set -euo pipefail

REPO_URL="${REPO_URL:-https://github.com/imanigma/caleto.git}"
BRANCH="${BRANCH:-dev}"
REPO_DIR="${REPO_DIR:-/opt/calcom}"
APP_HOST="${1:-${APP_HOST:-}}"

log() { echo "[bootstrap] $*"; }

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root (or with sudo)." >&2
  exit 1
fi

log "Installing packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends ca-certificates curl git openssl docker.io docker-compose-v2
systemctl enable --now docker

if ! swapon --show | grep -q .; then
  log "Adding 4G swap"
  if ! fallocate -l 4G /swapfile 2>/dev/null; then
    dd if=/dev/zero of=/swapfile bs=1M count=4096
  fi
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

if [ -z "$APP_HOST" ]; then
  log "Detecting public IP"
  # ArvanCloud attaches the public IPv4 directly to eth0.
  IP="$(ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1 || true)"
  if [ -z "$IP" ]; then
    for url in \
      "http://169.254.169.254/latest/meta-data/public-ipv4" \
      "https://api.ipify.org" \
      "https://ifconfig.me/ip"; do
      IP="$(curl -fsS --max-time 6 "$url" 2>/dev/null || true)"
      [ -n "$IP" ] && break
    done
  fi
  if [ -z "$IP" ]; then
    echo "Could not detect the public IP. Re-run with a hostname: bash bootstrap.sh cal.example.ir" >&2
    exit 1
  fi
  APP_HOST="${IP}.sslip.io"
fi
log "Public host: $APP_HOST"

if [ ! -d "$REPO_DIR/.git" ]; then
  log "Cloning $REPO_URL ($BRANCH)"
  git clone --branch "$BRANCH" "$REPO_URL" "$REPO_DIR"
else
  log "Updating $REPO_DIR"
  git -C "$REPO_DIR" fetch origin "$BRANCH"
  git -C "$REPO_DIR" checkout "$BRANCH"
  git -C "$REPO_DIR" reset --hard "origin/$BRANCH"
fi

cd "$REPO_DIR/deploy/arvancloud"
umask 077

if [ ! -f .env.production ]; then
  log "Generating .env.production"
  POSTGRES_PASSWORD="$(openssl rand -hex 16)"
  NEXTAUTH_SECRET="$(openssl rand -base64 32)"
  CALENDSO_ENCRYPTION_KEY="$(openssl rand -base64 24)"
  CRON_API_KEY="$(openssl rand -hex 32)"
  cat > .env.production <<EOF
APP_HOST=$APP_HOST
NEXT_PUBLIC_WEBAPP_URL=https://$APP_HOST
NEXTAUTH_URL=https://$APP_HOST
NEXT_PUBLIC_WEBSITE_URL=https://$APP_HOST
NEXT_PUBLIC_EMBED_LIB_URL=https://$APP_HOST/embed/embed.js
ALLOWED_HOSTNAMES='"$APP_HOST"'
NEXT_PUBLIC_DEFAULT_LOCALE=fa
NEXT_PUBLIC_APP_NAME=Cal.diy
NEXT_PUBLIC_COMPANY_NAME=Cal.diy
NEXT_PUBLIC_SUPPORT_MAIL_ADDRESS=help@$APP_HOST
POSTGRES_USER=calcom
POSTGRES_PASSWORD=$POSTGRES_PASSWORD
POSTGRES_DB=calcom
DATABASE_HOST=database:5432
DATABASE_URL=postgresql://calcom:$POSTGRES_PASSWORD@database:5432/calcom
DATABASE_DIRECT_URL=postgresql://calcom:$POSTGRES_PASSWORD@database:5432/calcom
NEXTAUTH_SECRET=$NEXTAUTH_SECRET
CALENDSO_ENCRYPTION_KEY=$CALENDSO_ENCRYPTION_KEY
CRON_API_KEY=$CRON_API_KEY
CALCOM_TELEMETRY_DISABLED=1
ORGANIZATIONS_ENABLED=false
NEXT_PUBLIC_DISABLE_SIGNUP=
EMAIL_FROM=notifications@$APP_HOST
EMAIL_FROM_NAME=Cal.diy
EMAIL_SERVER_HOST=
EMAIL_SERVER_PORT=587
EMAIL_SERVER_USER=
EMAIL_SERVER_PASSWORD=
EOF
else
  log "Keeping existing .env.production"
fi

set -a
# shellcheck disable=SC1091
. ./.env.production
set +a

if ! grep -q '^BUILD_DATABASE_URL=' .env.production; then
  echo "BUILD_DATABASE_URL=postgresql://calcom:$POSTGRES_PASSWORD@127.0.0.1:5432/calcom" >> .env.production
  export BUILD_DATABASE_URL="postgresql://calcom:$POSTGRES_PASSWORD@127.0.0.1:5432/calcom"
fi

log "Starting database"
docker compose --env-file .env.production -f docker-compose.prod.yml up -d database
for _ in $(seq 1 60); do
  if docker compose --env-file .env.production -f docker-compose.prod.yml exec -T database \
    pg_isready -U "$POSTGRES_USER" -d "$POSTGRES_DB" >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

log "Building Cal.diy (first build can take 10-30 minutes)"
DOCKER_BUILDKIT=0 docker compose --env-file .env.production -f docker-compose.prod.yml build calcom
log "Starting stack"
docker compose --env-file .env.production -f docker-compose.prod.yml up -d

log "Installing cron jobs"
CRON_LINE="*/5 * * * * curl -fsS -X POST -H 'authorization: $CRON_API_KEY' http://localhost:3000/api/cron/bookingReminder >/dev/null 2>&1"
( crontab -l 2>/dev/null | grep -v 'api/cron/bookingReminder' || true; echo "$CRON_LINE" ) | crontab -
BACKUP_LINE="30 2 * * * bash $REPO_DIR/deploy/arvancloud/backup.sh >> /var/log/calcom-backup.log 2>&1"
( crontab -l 2>/dev/null | grep -v 'backup.sh' || true; echo "$BACKUP_LINE" ) | crontab -

echo
echo "Deployed: https://$APP_HOST"
echo "Logs:     docker compose --env-file .env.production -f docker-compose.prod.yml logs -f calcom"
echo "Restart:  docker compose --env-file .env.production -f docker-compose.prod.yml restart calcom"
