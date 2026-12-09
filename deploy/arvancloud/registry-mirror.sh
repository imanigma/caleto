#!/bin/bash
# Docker Hub returns 403 to Iranian IPs. Use Iranian registry mirrors instead.
set -eu

mkdir -p /etc/docker
cat > /etc/docker/daemon.json <<'EOF'
{
  "registry-mirrors": [
    "https://docker.arvancloud.ir",
    "https://registry.docker.ir"
  ]
}
EOF

systemctl daemon-reload
systemctl restart docker
sleep 3
docker info | grep -A3 "Registry Mirrors" || true
