#!/bin/bash
# Run as root on the NEW server (Debian or Ubuntu), once, before importing.
# Installs the system packages NOC-X needs. It does not touch the firewall or SSH.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo 'Run as root.' >&2; exit 1; }
command -v apt-get >/dev/null || { echo 'This script expects Debian or Ubuntu (apt-get).' >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y nginx certbot restic python3 sqlite3 curl ca-certificates openssh-client util-linux

getent passwd nocx >/dev/null || useradd --system --home-dir /var/lib/nocx --shell /usr/sbin/nologin nocx
install -d -o nocx -g nocx -m 700 /var/lib/nocx
install -d -m 700 /var/lib/nocx-backup
install -d -m 755 /opt/nocx /opt/nocx/releases /var/www/nocx-acme

timedatectl set-timezone UTC 2>/dev/null || true
echo
echo 'Packages installed and the nocx user created.'
echo 'Make sure the firewall allows SSH (22) and HTTP/HTTPS (80, 443) before the move.'
