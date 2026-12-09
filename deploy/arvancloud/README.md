# Cal.diy on ArvanCloud (single-VM production)

This kit deploys this fork as a Persian-first, multi-user instance on one ArvanCloud IaaS VM, with PostgreSQL and Redis in Docker, Caddy for TLS, and `sslip.io` for a free HTTPS hostname (no domain required).

> **Blocker:** the ArvanCloud wallet on this account is **negative** (`-2,033,551 IRR`). Top it up before creating paid resources.

## What this kit includes

- `bootstrap.sh` — installs Docker, adds swap, clones the repo, generates secrets, builds and starts the stack, installs cron and backups.
- `docker-compose.prod.yml` — `calcom` (web), `database` (PostgreSQL 16), `redis`, `caddy` (TLS).
- `Caddyfile` — automatic HTTPS for `APP_HOST`.
- `.env.production.example` — full environment template.
- `backup.sh` — nightly `pg_dump`, 7-day retention.

## Resource plan

| Resource | Spec | Notes |
| --- | --- | --- |
| VM | Ubuntu 24.04, 4 vCPU / 8 GB / 80 GB | `c4-medium2` class; 8 GB + 4 GB swap is the practical minimum for the build |
| Firewall | inbound 22 (your IP), 80, 443 | Use a dedicated security group |
| Public IPv4 | required | Needed for `sslip.io` and TLS |
| Domain | optional | `sslip.io` works for the first deploy; a real `.ir` domain + ArvanCloud CDN is recommended for customers |
| Object Storage | optional | For off-box backups/recordings |
| DBaaS | optional | The kit runs Postgres locally; migrate to DBaaS for HA later |

Estimated monthly cost: one 4 vCPU / 8 GB VM (~a few million IRR) plus a small public IPv4. Check the ArvanCloud panel/catalog for current pricing.

## One-time steps (once the wallet is funded)

1. Create a firewall allowing `22`, `80`, `443`.
2. Create a VM:
   - region `ir-thr-ba1`
   - image Ubuntu `24.04`
   - flavor 4 vCPU / 8 GB
   - disk 80 GB
   - public IPv4
   - attach the firewall
   - optional `initScript`: paste the contents of `cloud-init.sh` (ArvanCloud wraps it in `runcmd`, so it must be a **shell script**, not `#cloud-config`)
3. If you did not use `cloud-init.sh`, SSH in and run:
   ```bash
   sudo REPO_URL=https://github.com/imanigma/caleto.git BRANCH=dev bash deploy/arvancloud/bootstrap.sh
   ```
4. Open `https://<vm-ip>.sslip.io` and complete the setup wizard.
5. Set a real SMTP provider in `.env.production`, then restart `calcom`.

## Operations

```bash
cd /opt/calcom/deploy/arvancloud
docker compose --env-file .env.production -f docker-compose.prod.yml logs -f calcom
docker compose --env-file .env.production -f docker-compose.prod.yml restart calcom
docker compose --env-file .env.production -f docker-compose.prod.yml pull
bash backup.sh
```

Update flow:

```bash
cd /opt/calcom && git pull
cd deploy/arvancloud
bash rebuild.sh          # logs to /var/log/calcom-rebuild.log
```

## Iranian network prerequisites

Iranian IPs are blocked by several upstreams. Without these, the deploy fails
partway through a long build:

- **Docker Hub → 403.** Configure registry mirrors on the VM (`registry-mirror.sh`):
  `https://docker.arvancloud.ir`, then `https://registry.docker.ir`.
- **`deb.debian.org` → connection failed.** The runtime image's `apt-get` uses
  `https://mirror.arvancloud.ir` via the `DEBIAN_MIRROR` /
  `DEBIAN_SECURITY_MIRROR` build args in `docker-compose.prod.yml`.
- **GitHub private repos** prompt for credentials; keep the repo public or use a
  deploy key.

The first build on a fresh VM takes 30–60 minutes (thousands of packages,
Next.js, Prisma, 153 integrations). Docker layer cache makes retries cheap and
subsequent deploys minutes.

## Not included yet (required before selling to customers)

- **Jalali calendar** (display + date pickers) — needs a dedicated implementation.
- **Iranian payment gateway** (Zarinpal/IDPay/NextPay).
- **Iranian SMS** (Kavenegar/SMS.ir) and OTP login.
- **Local video** (Jitsi) instead of Daily.co.
- **Real email provider** — signup verification and booking emails need SMTP.
- **Branding** — name, logo, favicon, legal pages.
- **Teams/organizations** — not present in Cal.diy.
- **Samandehi / e-namad / terms / privacy / invoices**.

## Security notes

- `sslip.io` hostnames are public and predictable. Use a real domain and ArvanCloud CDN/WAF before launch.
- Restrict SSH to your IP.
- Keep `.env.production` private; it contains DB and auth secrets.
- Backups currently stay on the VM. Copy them to ArvanCloud Object Storage for real disaster recovery.
- The default firewall in the account allows all traffic; create a dedicated one.
