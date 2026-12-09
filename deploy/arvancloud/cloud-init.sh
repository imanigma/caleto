#!/bin/bash
# ArvanCloud runs this as a shell script (it is embedded in cloud-init runcmd).
# Keep it POSIX-friendly and idempotent.
set -eu

# ArvanCloud's Ubuntu image can boot without a usable resolver, which breaks apt.
printf 'nameserver 217.218.127.127\nnameserver 217.218.155.155\n' > /etc/resolv.conf
chmod 644 /etc/resolv.conf

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y git curl ca-certificates docker.io docker-compose-v2
systemctl enable --now docker

# The Cal.diy build needs headroom; add swap if the VM has none.
if ! swapon --show | grep -q .; then
  if ! fallocate -l 4G /swapfile 2>/dev/null; then
    dd if=/dev/zero of=/swapfile bs=1M count=4096
  fi
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

rm -rf /opt/calcom
git clone --branch dev https://github.com/imanigma/caleto.git /opt/calcom
cd /opt/calcom
bash deploy/arvancloud/bootstrap.sh
