# 7. Deployment and Operations

See also [deploy/README.md](../deploy/README.md), which this document builds on.

## 7.1 Deployment topology

```mermaid
flowchart TB
  DNS[Production domain] --> CF[Cloudflare proxy]
  CF -->|443| NG
  subgraph VPS["VPS (single node)"]
    NG[nginx<br/>nms-http.conf: ACME + 301<br/>nms-https.conf: proxy → 127.0.0.1:3000]
    SVC[systemd nocx.service<br/>Node 24.22.2 · user nocx]
    DBF[(/var/lib/nocx/nocx.sqlite)]
    REL[/opt/nocx/releases/&lt;date&gt;-&lt;name&gt;/]
    CUR[/opt/nocx/current → release/]
    BT[nocx-backup.timer hourly]
    MT[nocx-backup-maintenance.timer Sun 03:30 UTC]
  end
  BKH[(Off-site backup host<br/>SFTP, restic repository)]
  NG --> SVC --> DBF
  CUR --> REL
  SVC -.runs.-> CUR
  BT --> BKH
  MT --> BKH
  WGHUB[WireGuard hub<br/>nocx-wireguard-agent] -->|HTTPS| CF
  COLL[Collector hosts<br/>cudy-discovery-agent] -->|HTTPS| CF
```

| Path | Purpose |
|---|---|
| `/opt/nocx/releases/<date>-<name>/` | Immutable releases (`dist/`, `runtime/`, `lib/`, `tests/`), owned by root, not group- or world-writable |
| `/opt/nocx/current` | Symlink to the active release |
| `/opt/nocx-runtime/node-v24.22.2-linux-x64/` | Pinned Node (24+ is needed for `node:sqlite` `setReturnArrays`) |
| `/var/lib/nocx/nocx.sqlite` | Production database |
| `/etc/nocx/` | Runtime and backup secrets (root:nocx 750) |
| `/var/lib/nocx-backup/` | Backup staging, cache and lock |

## 7.2 Services

| Unit | Type | Schedule | What it does |
|---|---|---|---|
| `nocx.service` | simple, `Restart=on-failure` | always | Runs `runtime/server.mjs` with hardening: `ProtectSystem=strict`, `ProtectHome`, `PrivateTmp`, `NoNewPrivileges`, empty `CapabilityBoundingSet`, IPv4/IPv6/Unix sockets only, `UMask=0077` |
| `nocx-backup.service` / `.timer` | oneshot | hourly (±2 min, persistent) | Takes an online SQLite backup, checks integrity and FKs, writes a manifest, runs restic backup of DB + releases + `/etc/nocx` + nginx + certificates + units, then applies retention |
| `nocx-backup-maintenance.service` / `.timer` | oneshot | Sundays 03:30 UTC | `restic check && restic prune` under the same lock |

The application's own `scheduled()` work (rollups, counter cleanup) runs inside
`nocx.service` on an hourly in-process timer. It isn't a systemd timer.

## 7.3 Release procedure

1. Build `dist/`. (The page source isn't in this repository; see the design
   review.)
2. Copy `dist/`, `runtime/`, `lib/` and `tests/` to
   `/opt/nocx/releases/<date>-<name>/`.
3. Test with the pinned Node against the live DB, which the smoke test copies to
   a temp file and never changes:
   ```sh
   NOCX_RELEASE=/opt/nocx/releases/<new> \
   /opt/nocx-runtime/node-v24.22.2-linux-x64/bin/node --test \
     runtime/adapter.test.mjs runtime/smoke.test.mjs tests/wireguard-snmp-migration.test.mjs
   ```
4. Apply any new SQL migrations (back up first).
5. `ln -sfn /opt/nocx/releases/<new> /opt/nocx/current && systemctl restart nocx`
6. `curl -fsS http://127.0.0.1:3000/_health`

**Rollback:** point `current` at the previous release and restart. Schema
migrations are forward-only, so restore from backup if a migration must be
undone.

**Downtime:** a restart drops connections briefly (`TimeoutStopSec=30`; the
server drains `waitUntil` work before it exits). There is no blue/green setup.

## 7.4 Backup and restore

| Aspect | Design |
|---|---|
| Method | SQLite online backup API (256 pages per step), so writers aren't blocked for long |
| Validation | `integrity_check` = ok, `foreign_key_check` empty, table counts in `manifest.json` |
| Transport and storage | restic (encrypted, deduplicated) over SFTP, using a dedicated SSH config and key |
| Retention | 24 hourly · 30 daily · 8 weekly · 6 monthly |
| Recovery point objective | ≤ 1 hour |
| Concurrency | `flock` on `/var/lib/nocx-backup/backup.lock`; a second run exits right away |
| Restore | `nocx-restic restore <snapshot> --target <dir>`, stop `nocx`, replace the DB file (owner `nocx`, mode 600), start `nocx`, check `/_health` and the smoke test |

Restore exercises can be recorded in-app (`restore_exercises`, shown in Platform
Resilience).

## 7.5 Field agent installation

**WireGuard hub (provisioning agent):** run `nocx-wireguard-install.sh` as root
on a Linux host that already has a WireGuard interface. It needs `python3`,
`wg`, `ip`, `ping`, `systemctl` and `snmpget`. It downloads the agent from the
NOC-X origin (redirects refused), asks on `/dev/tty` for the interface, address
pool and server address, and the provisioner token, then installs a systemd
service.

**Collector:** `cudy-discovery-agent.py` runs as a long-lived service on a host
that can reach the managed devices. It needs a collector ID and token, which are
rotated from Settings → Collectors.

## 7.6 Monitoring the platform itself

| Signal | Where |
|---|---|
| Liveness | `GET /_health` (no DB access) |
| Collector authentication failures | Logged by the worker with path, collector ID and token lengths only, never the token |
| App errors | `journalctl -u nocx` (errors are logged by name only, without user data) |
| Backups | `journalctl -u nocx-backup`, restic snapshots list |
| In-app evidence | Platform, Platform Resilience, Production Readiness and Release Assurance modules (`platform_health_checks`, `backup_runs`, `readiness_decisions`, `security_control_evidence`) |

## 7.7 Running locally

```sh
NOCX_RELEASE=$PWD NOCX_DATABASE=/path/to/copy.sqlite \
NOCX_PUBLIC_ORIGIN=https://<production-domain> node runtime/server.mjs
```

The Host check only allows the public host or `127.0.0.1:3000`, so browse to
`http://127.0.0.1:3000`. The session cookie is `Secure`, so signing in over plain
HTTP only works on localhost in browsers that treat it as a secure context.
