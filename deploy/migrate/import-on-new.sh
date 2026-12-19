#!/bin/bash
# Run as root on the NEW server, after prepare-new.sh.
#
#   import-on-new.sh /root/nocx-migration-rehearsal-<time>.tar   Trial run; can be repeated.
#   import-on-new.sh /root/nocx-migration-final-<time>.tar       The real move; also turns on backups.
#
# The mode comes from the bundle. Re-running replaces the database and configuration with the bundle's.
set -euo pipefail
umask 077

bundle=${1:-}
[ -f "$bundle" ] || { echo "Usage: $0 /root/nocx-migration-<mode>-<time>.tar" >&2; exit 2; }
[ "$(id -u)" = 0 ] || { echo 'Run as root.' >&2; exit 1; }
getent passwd nocx >/dev/null || { echo 'Run prepare-new.sh first.' >&2; exit 1; }

work=$(mktemp -d /root/nocx-import-work.XXXXXX)
trap 'rm -rf "$work"' EXIT
tar -C "$work" -xpf "$bundle"
. "$work/MANIFEST"
echo "==> Importing a $mode bundle made on $source_host at $created_at"

. /etc/os-release
if [ "$ID" != "$os_id" ] || [ "$VERSION_ID" != "$os_version" ]; then
  echo "WARNING: old server ran $os_id $os_version, this one runs $ID $VERSION_ID."
  echo '         The nginx configuration is copied as-is; nginx -t below will catch problems.'
fi

echo '==> Checking the database copy'
(cd "$work/db" && sha256sum -c nocx.sqlite.sha256)

echo '==> Stopping NOC-X here if it is already running'
systemctl stop nocx 2>/dev/null || true

if [ ! -e /etc/nginx.before-nocx ]; then
  echo '==> Keeping the original nginx configuration in /etc/nginx.before-nocx'
  cp -a /etc/nginx /etc/nginx.before-nocx
fi
rm -rf /etc/nginx /etc/nocx

echo '==> Installing release, Node runtime, configuration, certificates and units'
tar -C / --same-owner -xpf "$work/files.tar"
ln -sfn "$release" /opt/nocx/current
chown -R root:root "$release" /opt/nocx-runtime
chmod -R go-w "$release"
install -d -o nocx -g nocx -m 700 /var/lib/nocx
install -d -m 700 /var/lib/nocx-backup
install -d -m 755 /var/www/nocx-acme
rm -f /var/lib/nocx/nocx.sqlite-wal /var/lib/nocx/nocx.sqlite-shm
install -o nocx -g nocx -m 600 "$work/db/nocx.sqlite" /var/lib/nocx/nocx.sqlite
cp "$work/db/table-counts.json" /var/lib/nocx-backup/imported-table-counts.json

node=/opt/nocx-runtime/node-v24.22.2-linux-x64/bin/node
echo '==> Running the release tests against the imported database'
NOCX_RELEASE=/opt/nocx/current NOCX_DATABASE=/var/lib/nocx/nocx.sqlite \
  "$node" --test "$release/runtime/adapter.test.mjs" "$release/runtime/smoke.test.mjs" \
  $( [ -f "$release/tests/wireguard-snmp-migration.test.mjs" ] && echo "$release/tests/wireguard-snmp-migration.test.mjs" )

echo '==> Starting NOC-X'
systemctl daemon-reload
systemctl enable --now nocx
for i in $(seq 1 30); do
  curl -fsS http://127.0.0.1:3000/_health >/dev/null 2>&1 && break
  sleep 1
done
curl -fsS http://127.0.0.1:3000/_health; echo

echo '==> Checking and loading the nginx configuration'
nginx -t
systemctl enable nginx
systemctl restart nginx

echo '==> Checking the off-server backup connection (read-only)'
if /usr/local/sbin/nocx-restic snapshots --host nocx-vps --latest 1 >/dev/null 2>&1; then
  echo '    Backup repository reachable.'
  backup_ok=1
else
  echo '    WARNING: cannot reach the backup repository from this server.'
  echo '    The backup host may only accept the old server IP. See README, "Backups".'
  backup_ok=0
fi

domain=$(sed -n 's/^Environment=NOCX_PUBLIC_ORIGIN=https:\/\///p' /etc/systemd/system/nocx.service)
echo
if [ "$mode" = final ]; then
  if [ "$backup_ok" = 1 ]; then
    systemctl enable --now nocx-backup.timer nocx-backup-maintenance.timer
    echo 'Hourly backups are ON for this server.'
  else
    echo 'Hourly backups are OFF until the backup connection works. Then run:'
    echo '  systemctl enable --now nocx-backup.timer nocx-backup-maintenance.timer'
  fi
  echo
  echo "NOC-X is running here. Now point the DNS record for $domain at this server (README, step 4)."
else
  echo 'Rehearsal import done. Backups stay off here during rehearsals.'
fi
echo "Check it through nginx before changing DNS:"
echo "  curl -fsS --resolve $domain:443:127.0.0.1 https://$domain/_health"
