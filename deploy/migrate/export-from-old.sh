#!/bin/bash
# Run as root on the CURRENT production server.
#
#   export-from-old.sh --rehearsal   Copy everything while NOC-X keeps running (no downtime).
#   export-from-old.sh --final       Stop NOC-X, take a last off-server backup, then copy everything.
#                                    NOC-X stays stopped here afterwards; see README for rollback.
#
# Writes /root/nocx-migration-<mode>-<time>.tar (mode 600). It contains secrets: move it only over SSH
# and delete it from both servers once the move is finished.
set -euo pipefail
umask 077

mode=${1:-}
case "$mode" in --rehearsal|--final) ;; *) echo "Usage: $0 --rehearsal | --final" >&2; exit 2 ;; esac
[ "$(id -u)" = 0 ] || { echo 'Run as root.' >&2; exit 1; }

release=$(readlink -f /opt/nocx/current)
[ -d "$release/dist" ] || { echo "No active release at /opt/nocx/current." >&2; exit 1; }
[ -f /var/lib/nocx/nocx.sqlite ] || { echo 'No database at /var/lib/nocx/nocx.sqlite.' >&2; exit 1; }

stamp=$(date -u +%Y%m%dT%H%M%SZ)
work=$(mktemp -d /root/nocx-migration-work.XXXXXX)
trap 'rm -rf "$work"' EXIT
out=/root/nocx-migration-${mode#--}-$stamp.tar

if [ "$mode" = --final ]; then
  echo '==> Stopping NOC-X and the backup timers on this server'
  systemctl stop nocx-backup.timer nocx-backup-maintenance.timer
  # Wait for a backup that is already running to finish.
  flock /var/lib/nocx-backup/backup.lock true
  systemctl stop nocx
  if [ "${NOCX_SKIP_FINAL_BACKUP:-0}" != 1 ]; then
    echo '==> Taking a last encrypted off-server backup (set NOCX_SKIP_FINAL_BACKUP=1 to skip)'
    systemctl start nocx-backup.service
  fi
  systemctl disable nocx nocx-backup.timer nocx-backup-maintenance.timer
fi

echo '==> Copying the database (consistent snapshot, integrity checked)'
mkdir -p "$work/db"
python3 - "$work/db" <<'PY'
import json, pathlib, sqlite3, sys, datetime
out = pathlib.Path(sys.argv[1])
src = sqlite3.connect('file:/var/lib/nocx/nocx.sqlite?mode=ro', uri=True, timeout=30)
dst = sqlite3.connect(out / 'nocx.sqlite')
src.backup(dst, pages=256, sleep=0.02)
assert dst.execute('PRAGMA integrity_check').fetchall() == [('ok',)], 'integrity check failed'
assert dst.execute('PRAGMA foreign_key_check').fetchall() == [], 'foreign key check failed'
tables = [r[0] for r in dst.execute("SELECT name FROM sqlite_schema WHERE type='table' AND name NOT GLOB 'sqlite_*'")]
counts = {t: dst.execute('SELECT count(*) FROM "%s"' % t.replace('"', '""')).fetchone()[0] for t in tables}
dst.close(); src.close()
(out / 'table-counts.json').write_text(json.dumps({'created_at': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'table_counts': counts}, indent=2))
print(f'    {len(tables)} tables, {sum(counts.values())} rows')
PY
(cd "$work/db" && sha256sum nocx.sqlite > nocx.sqlite.sha256)

echo '==> Recording what is being moved'
{
  . /etc/os-release
  printf 'mode=%q\n' "${mode#--}"
  printf 'created_at=%q\n' "$stamp"
  printf 'source_host=%q\n' "$(hostname)"
  printf 'release=%q\n' "$release"
  printf 'os_id=%q\n' "$ID"
  printf 'os_version=%q\n' "$VERSION_ID"
  printf 'nginx=%q\n' "$(nginx -v 2>&1 | sed 's/.*\///')"
  printf 'restic=%q\n' "$(restic version 2>/dev/null | awk '{print $2}')"
} > "$work/MANIFEST"

echo '==> Building the bundle'
paths=(
  "${release#/}"
  opt/nocx-runtime
  etc/nocx
  etc/letsencrypt
  etc/nginx
  usr/local/sbin/nocx-backup
  usr/local/sbin/nocx-restic
)
for unit in /etc/systemd/system/nocx*.service /etc/systemd/system/nocx*.timer; do paths+=("${unit#/}"); done
[ -d /var/www/nocx-acme ] && paths+=(var/www/nocx-acme)
tar -C / -cpf "$work/files.tar" "${paths[@]}"
tar -C "$work" -cpf "$out" MANIFEST db files.tar
chmod 600 "$out"

echo
echo "Bundle ready: $out ($(du -h "$out" | cut -f1))"
echo "Copy it to the new server, for example:"
echo "  scp $out root@155.133.27.27:/root/"
if [ "$mode" = --final ]; then
  echo
  echo 'NOC-X is now STOPPED on this server. Import the bundle on the new server and switch DNS.'
  echo 'To undo, run: systemctl enable --now nocx nocx-backup.timer nocx-backup-maintenance.timer'
fi
