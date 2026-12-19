# Moving NOC-X to a new server

This moves the live system, with all its data, from the current production
server to a new one (planned target: `155.133.27.27`). The domain name stays the
same.

## Why this is a small move

The collectors, the WireGuard hub and the routers all reach NOC-X through the
domain, which Cloudflare proxies. None of them know the server's IP address.
So once the new server is running, the only outside change is one Cloudflare DNS
record. No agent or router needs reconfiguring.

Expected downtime: a few minutes, from stopping NOC-X on the old server until
the DNS change takes effect. Cloudflare applies proxied DNS changes in seconds.

## What moves

| From the old server | Why |
| --- | --- |
| `/var/lib/nocx/nocx.sqlite` | All data. Copied as a consistent snapshot, integrity checked, with a checksum |
| The active release in `/opt/nocx/releases/` | The exact running application |
| `/opt/nocx-runtime/` | The pinned Node 24 runtime |
| `/etc/nocx/` | Collector token, WireGuard SNMP keys, backup credentials |
| `/etc/letsencrypt/` | TLS certificate, so HTTPS works before DNS moves |
| `/etc/nginx/` | Reverse proxy and Cloudflare real-IP settings |
| `nocx*` systemd units, `/usr/local/sbin/nocx-backup`, `nocx-restic` | Service and hourly backups |

The bundle contains secrets. Keep it root-only, move it only with `scp`, and
delete it from both servers when the move is done.

## Scripts

| Script | Where | What it does |
| --- | --- | --- |
| `export-from-old.sh --rehearsal` | old server | Builds a bundle while NOC-X keeps running |
| `export-from-old.sh --final` | old server | Stops NOC-X and its backups, takes a last off-server backup, builds the bundle |
| `prepare-new.sh` | new server | Installs nginx, certbot, restic, python3, sqlite3; creates the `nocx` user |
| `import-on-new.sh <bundle>` | new server | Installs everything, runs the release tests on the imported data, starts NOC-X and nginx; turns on backups for a final bundle |

Copy the scripts to each server, for example:

```sh
scp deploy/migrate/export-from-old.sh root@<old-server>:/root/
scp deploy/migrate/prepare-new.sh deploy/migrate/import-on-new.sh root@155.133.27.27:/root/
```

## Steps

### 1. Prepare the new server (no downtime)

On `155.133.27.27`, ideally running the same Debian/Ubuntu version as the old
server:

```sh
bash /root/prepare-new.sh
```

Open ports 22, 80 and 443 in its firewall. Check that the old server can SSH to
it as root: `ssh root@155.133.27.27 true`.

### 2. Rehearse (no downtime)

On the old server:

```sh
bash /root/export-from-old.sh --rehearsal
scp /root/nocx-migration-rehearsal-*.tar root@155.133.27.27:/root/
```

On the new server:

```sh
bash /root/import-on-new.sh /root/nocx-migration-rehearsal-<time>.tar
```

It must finish with the tests passing, `/_health` answering, `nginx -t`
succeeding, and "Backup repository reachable". Then check it from your own
computer without touching DNS, by adding this line to your hosts file
(`/etc/hosts`, or `C:\Windows\System32\drivers\etc\hosts`):

```
155.133.27.27  <production-domain>
```

Open the site, sign in and look around. Remove the hosts line afterwards.
Anything you change during the rehearsal is thrown away by the final import.

### 3. Final move (short downtime)

Pick a quiet time. On the old server:

```sh
bash /root/export-from-old.sh --final
scp /root/nocx-migration-final-*.tar root@155.133.27.27:/root/
```

NOC-X is now stopped on the old server. On the new server:

```sh
bash /root/import-on-new.sh /root/nocx-migration-final-<time>.tar
```

### 4. Switch DNS

In the Cloudflare dashboard, edit the `A` record for the production domain:
set it to `155.133.27.27` and keep it **Proxied** (orange cloud). If there is an
`AAAA` record, update it to the new server's IPv6 address or delete it.

### 5. Check

- The site loads and you can sign in.
- Under Settings → Collectors, every collector checks in again within a few
  minutes. WireGuard routers report again.
- `systemctl list-timers 'nocx*'` on the new server shows the backup timers, and
  after the next hour `journalctl -u nocx-backup` shows a successful backup.
- `certbot renew --dry-run` succeeds (certificate renewal works from the new
  server).

### 6. Clean up

- Delete the bundles: `shred -u /root/nocx-migration-*.tar` on both servers.
- Keep the old server untouched, with NOC-X stopped, for about a week as a
  fallback. Then wipe it.

## Backups

Backups go over SFTP to the DOXA backup host, using the key and SSH settings in
`/etc/nocx/`. If the rehearsal says the repository is not reachable, the backup
host probably only accepts the old server's IP address: allow `155.133.27.27`
there (for example the `from=` option in its `authorized_keys`, or its firewall).
The new server keeps backing up under the same restic host name, `nocx-vps`, so
the backup history continues unbroken.

## Rollback

Before the DNS change, or soon after it:

1. On the new server: `systemctl disable --now nocx nocx-backup.timer nocx-backup-maintenance.timer`
2. On the old server: `systemctl enable --now nocx nocx-backup.timer nocx-backup-maintenance.timer`
3. In Cloudflare, point the `A` record back to the old server.

Anything recorded on the new server after the final export is lost on rollback,
so decide quickly.

## Things that could need attention

- **Only one server may run NOC-X at a time.** It runs scheduled jobs hourly,
  and both servers would write to the same backup repository. The final export
  disables NOC-X on the old server for this reason; don't turn it back on except
  to roll back.
- **Anything that allows the old server's IP address** must be updated: the
  backup host, and any firewall or allowlist you keep elsewhere.
- **Different OS version:** the nginx configuration is copied as-is. The import
  stops if `nginx -t` fails, and the original configuration is kept in
  `/etc/nginx.before-nocx`.
